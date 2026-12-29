// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_ALGEBRA_POLY_MUL_HPP
#define TORQUS_ALGEBRA_POLY_MUL_HPP

#include <concepts>
#include <cstddef>
#include <cstdint>
#include <type_traits>
#include <utility>

#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/detail/expr_trait.hpp"
#include "torqus/algebra/detail/schoolbook_poly_mul.hpp"
#include "torqus/algebra/poly.hpp"

namespace torqus {

// What a polynomial multiplication may return: Poly<Torus, N> itself, or an
// expression that evaluates to it.
template <typename R, typename Torus, uint32_t N>
concept poly_product_concept = requires {
  typename evaluated_type_t<std::remove_cvref_t<R>>;
} && std::same_as<evaluated_type_t<std::remove_cvref_t<R>>, Poly<Torus, N>>;

namespace poly_mul_detail {

template <typename T>
struct evaluated_or_self {
  using type = T;
};

template <typename T>
  requires requires { typename evaluated_type<T>::type; }
struct evaluated_or_self<T> {
  using type = typename evaluated_type<T>::type;
};

}  // namespace poly_mul_detail

// How a polynomial multiplication scheme sums products of lhs polynomials
// (Poly<uint_for_t<Torus>, N>) and rhs polynomials (Poly<Torus, N>):
//
//   acc = 0
//   acc += multiply(forward(lhs), forward(rhs))   (for each pair)
//   result = inverse(acc)
//
// PolyMul always provides multiply. A transform-based scheme (e.g. NTT)
// also provides forward, for both operand types, and inverse; its multiply
// then takes and returns transformed values. A scheme without them
// (SchoolbookPolyMul) multiplies coefficient-form polynomials, and forward
// and inverse here return their argument unchanged.
//
// lhs coefficients are small signed integers held in a BasicUInt of Torus's
// word as their residue modulo 2^w (w the bit width of that word): -3 is
// held as 2^w - 3. A forward that maps them into a field of its own (e.g. an
// NTT modulus) has to read values in the upper half of the word as negative,
// or they are no longer small.
template <typename PolyMul>
struct poly_mul_traits {
  // Whether PolyMul transforms a P (Poly<uint_for_t<Torus>, N> or
  // Poly<Torus, N>).
  template <typename P>
  static constexpr bool transforms =
      requires(const P& p) { PolyMul::forward(p); };

  template <typename P>
  static decltype(auto) forward(const P& p) {
    if constexpr (transforms<P>) {
      return PolyMul::forward(p);
    } else {
      return (p);
    }
  }

  template <typename Lhs, typename Rhs>
    requires requires(const Lhs& lhs, const Rhs& rhs) {
      PolyMul::multiply(lhs, rhs);
    }
  static decltype(auto) multiply(const Lhs& lhs, const Rhs& rhs) {
    return PolyMul::multiply(lhs, rhs);
  }

  template <typename Acc>
  static decltype(auto) inverse(const Acc& acc) {
    if constexpr (requires { PolyMul::inverse(acc); }) {
      return PolyMul::inverse(acc);
    } else {
      return (acc);
    }
  }

  // Whether summing `terms` products, each of a Poly<uint_for_t<Torus>, N>
  // whose coefficients have absolute value at most lhs_bound and a
  // Poly<Torus, N>, comes out right. A scheme whose sums can overflow (e.g. an
  // NTT whose modulus is too small for them) provides can_accumulate with these
  // template parameters; without it, any sum is taken to fit.
  template <typename Torus, uint32_t N, std::size_t terms,
            std::uint64_t lhs_bound>
  static constexpr bool can_accumulate = [] {
    if constexpr (requires {
                    {
                      PolyMul::template can_accumulate<Torus, N, terms,
                                                       lhs_bound>
                    } -> std::convertible_to<bool>;
                  }) {
      return static_cast<bool>(
          PolyMul::template can_accumulate<Torus, N, terms, lhs_bound>);
    } else {
      return true;
    }
  }();

  // What forward makes of a Poly<T, N>.
  template <typename T, uint32_t N>
  using transformed_type =
      std::remove_cvref_t<decltype(forward(std::declval<const Poly<T, N>&>()))>;

  // The sum of products, starting from a value-initialized (zero) one.
  template <typename Torus, uint32_t N>
  using accumulator_type = typename poly_mul_detail::evaluated_or_self<
      std::remove_cvref_t<decltype(multiply(
          forward(std::declval<const Poly<uint_for_t<Torus>, N>&>()),
          forward(std::declval<const Poly<Torus, N>&>())))>>::type;
};

template <typename PolyMul, typename Torus, uint32_t N>
using poly_mul_accumulator_t =
    typename poly_mul_traits<PolyMul>::template accumulator_type<Torus, N>;

// A polynomial multiplication scheme computing the negacyclic product
// lhs * rhs mod (X^N + 1) through poly_mul_traits: products accumulate into
// a zero-initialized accumulator, and inverse turns the sum into
// Poly<Torus, N> or an expression evaluating to it.
template <typename PolyMul, typename Torus, uint32_t N>
concept poly_mul_concept =
    requires(const Poly<uint_for_t<Torus>, N>& lhs, const Poly<Torus, N>& rhs) {
      poly_mul_traits<PolyMul>::multiply(
          poly_mul_traits<PolyMul>::forward(lhs),
          poly_mul_traits<PolyMul>::forward(rhs));
    } &&
    std::default_initializable<poly_mul_accumulator_t<PolyMul, Torus, N>> &&
    requires(poly_mul_accumulator_t<PolyMul, Torus, N>& acc,
             const Poly<uint_for_t<Torus>, N>& lhs, const Poly<Torus, N>& rhs) {
      acc += poly_mul_traits<PolyMul>::multiply(
          poly_mul_traits<PolyMul>::forward(lhs),
          poly_mul_traits<PolyMul>::forward(rhs));
      {
        poly_mul_traits<PolyMul>::inverse(acc)
      } -> poly_product_concept<Torus, N>;
    };

// Direct O(N^2) evaluation, with no transform. Returns the convolution
// expression, so += into a Poly accumulates it with no temporary.
struct SchoolbookPolyMul {
  template <typename Lhs, typename Rhs>
  static auto multiply(const Lhs& lhs, const Rhs& rhs) {
    return SchoolbookPolyMulExpr<Lhs, Rhs>(lhs, rhs);
  }
};

}  // namespace torqus

#endif  // TORQUS_ALGEBRA_POLY_MUL_HPP
