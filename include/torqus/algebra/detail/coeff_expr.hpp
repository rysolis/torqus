// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_ALGEBRA_DETAIL_COEFF_EXPR_HPP
#define TORQUS_ALGEBRA_DETAIL_COEFF_EXPR_HPP

#include <concepts>
#include <cstddef>
#include <cstdint>
#include <functional>
#include <type_traits>

#include "torqus/algebra/detail/expr_trait.hpp"
#include "torqus/algebra/poly.hpp"

namespace torqus {

// Polynomial expressions computed coefficient by coefficient: nothing is
// computed until the expression is assigned or added to a Poly, or read
// with operator[]. An expression holds the Polys it reads by reference and
// its subexpressions by value, so evaluate it while those Polys are alive.

template <typename E>
concept coeff_expr_concept =
    std::derived_from<std::remove_cvref_t<E>, coeff_expr_tag>;

namespace coeff_expr_detail {

template <typename P>
struct is_poly : std::false_type {};

template <typename T, uint32_t N>
struct is_poly<Poly<T, N>> : std::true_type {};

template <typename P>
concept operand = is_poly<P>::value || coeff_expr_concept<P>;

template <typename P>
using stored = std::conditional_t<coeff_expr_concept<P>, P, const P&>;

// Whether operand p is, or reads, the object at addr.
template <typename P>
bool reads(const P& p, const void* addr) {
  if constexpr (coeff_expr_concept<P>) {
    return p.reads(addr);
  } else {
    return static_cast<const void*>(&p) == addr;
  }
}

}  // namespace coeff_expr_detail

template <typename E>
  requires coeff_expr_concept<E>
struct evaluated_type<E> {
  using type = Poly<typename E::value_type, E::size()>;
};

template <typename E>
  requires coeff_expr_concept<E>
struct accumulate_impl<E> {
  template <typename Out, typename AddOp, typename SubOp>
  static void apply(Out& out, const E& expr, AddOp add_op, SubOp /*sub_op*/) {
    // An expression reading out would see coefficients already written, so
    // it is computed whole before any is.
    if (expr.reads(&out)) {
      const evaluated_type_t<E> value([&expr](uint32_t i) { return expr[i]; });
      for (size_t i = 0; i < E::size(); ++i) {
        add_op(out[i], value[i]);
      }
      return;
    }
    for (size_t i = 0; i < E::size(); ++i) {
      add_op(out[i], expr[i]);
    }
  }
};

// lhs[i] + rhs[i] or lhs[i] - rhs[i], by Op.
template <typename Lhs, typename Rhs, typename Op>
class CoeffBinaryExpr : public coeff_expr_tag {
 public:
  using value_type = typename Lhs::value_type;
  static constexpr uint32_t size() { return Lhs::size(); }

  CoeffBinaryExpr(const Lhs& lhs, const Rhs& rhs) : lhs_(lhs), rhs_(rhs) {}

  value_type operator[](size_t i) const {
    return Op{}(static_cast<value_type>(lhs_[i]),
                static_cast<value_type>(rhs_[i]));
  }

  bool reads(const void* addr) const {
    return coeff_expr_detail::reads(lhs_, addr) ||
           coeff_expr_detail::reads(rhs_, addr);
  }

 private:
  coeff_expr_detail::stored<Lhs> lhs_;
  coeff_expr_detail::stored<Rhs> rhs_;
};

template <typename Lhs, typename Rhs>
concept coeff_binary_operands =
    coeff_expr_detail::operand<Lhs> && coeff_expr_detail::operand<Rhs> &&
    (coeff_expr_concept<Lhs> || coeff_expr_concept<Rhs>) &&
    std::same_as<typename Lhs::value_type, typename Rhs::value_type> &&
    (Lhs::size() == Rhs::size());

template <typename Lhs, typename Rhs>
  requires coeff_binary_operands<Lhs, Rhs>
[[nodiscard]] CoeffBinaryExpr<Lhs, Rhs, std::plus<>> operator+(const Lhs& lhs,
                                                               const Rhs& rhs) {
  return {lhs, rhs};
}

template <typename Lhs, typename Rhs>
  requires coeff_binary_operands<Lhs, Rhs>
[[nodiscard]] CoeffBinaryExpr<Lhs, Rhs, std::minus<>> operator-(
    const Lhs& lhs, const Rhs& rhs) {
  return {lhs, rhs};
}

}  // namespace torqus

#endif  // TORQUS_ALGEBRA_DETAIL_COEFF_EXPR_HPP
