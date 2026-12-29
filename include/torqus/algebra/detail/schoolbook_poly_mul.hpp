// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_ALGEBRA_DETAIL_SCHOOLBOOK_POLY_MUL_HPP
#define TORQUS_ALGEBRA_DETAIL_SCHOOLBOOK_POLY_MUL_HPP

#include <concepts>
#include <cstddef>
#include <optional>

#include "torqus/algebra/detail/expr_trait.hpp"
#include "torqus/algebra/poly.hpp"

namespace torqus {

// The negacyclic product lhs * rhs mod (X^N + 1), evaluated directly in
// O(N^2) when accumulated into a Poly.
template <typename Lhs, typename Rhs>
class SchoolbookPolyMulExpr : public expr_tag {
 public:
  SchoolbookPolyMulExpr(const Lhs& lhs, const Rhs& rhs)
      : lhs_(lhs), rhs_(rhs) {}

  const Lhs& lhs_;
  const Rhs& rhs_;
};

template <typename Lhs, typename Rhs>
struct evaluated_type<SchoolbookPolyMulExpr<Lhs, Rhs>> {
  using type = Poly<typename Rhs::value_type, Rhs::size()>;
};

template <typename Lhs, typename Rhs>
struct accumulate_impl<SchoolbookPolyMulExpr<Lhs, Rhs>> {
  // The operand itself when it already is a T, else evaluated into copy. An
  // operand that is out is copied too, as out is written while it is read.
  template <typename T, typename Operand, typename Out>
  static const T* operand(const Operand& op, const Out& out,
                          std::optional<T>& copy) {
    if constexpr (std::same_as<Operand, T>) {
      if (static_cast<const void*>(&op) != static_cast<const void*>(&out)) {
        return &op;
      }
    }
    return &copy.emplace(op);
  }

  template <typename Out, typename AddOp, typename SubOp>
  static void apply(Out& out, const SchoolbookPolyMulExpr<Lhs, Rhs>& expr,
                    AddOp add_op, SubOp sub_op) {
    using lhs_type = evaluated_type_t<Lhs>;
    using rhs_type = evaluated_type_t<Rhs>;

    std::optional<lhs_type> lhs_copy;
    std::optional<rhs_type> rhs_copy;
    const lhs_type& lhs = *operand(expr.lhs_, out, lhs_copy);
    const rhs_type& rhs = *operand(expr.rhs_, out, rhs_copy);

    constexpr size_t N = rhs_type::size();

    // i + j reaches N at j = N - i, where X^(i + j) wraps to -X^(i + j - N).
    // Splitting the inner loop there leaves neither half a branch, so both
    // vectorize.
    for (size_t i = 0; i < N; ++i) {
      for (size_t j = 0; j < N - i; ++j) {
        const auto term = static_cast<lhs_type::value_type>(lhs[i]) *
                          static_cast<rhs_type::value_type>(rhs[j]);
        add_op(out[i + j], term);
      }
      for (size_t j = N - i; j < N; ++j) {
        const auto term = static_cast<lhs_type::value_type>(lhs[i]) *
                          static_cast<rhs_type::value_type>(rhs[j]);
        sub_op(out[i + j - N], term);
      }
    }
  }
};

}  // namespace torqus

#endif  // TORQUS_ALGEBRA_DETAIL_SCHOOLBOOK_POLY_MUL_HPP