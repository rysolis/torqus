// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef ALGEBRA_POLY_MUL_HPP
#define ALGEBRA_POLY_MUL_HPP

#include <concepts>
#include <cstdint>
#include <type_traits>

#include "primitive/uint.hpp"

#include "algebra/detail/expr_trait.hpp"
#include "algebra/detail/schoolbook_poly_mul.hpp"
#include "algebra/poly.hpp"

// What a polynomial multiplication may return: Poly<Torus, N> itself, or an
// expression that evaluates to it.
template <typename R, typename Torus, uint32_t N>
concept poly_product_concept = requires {
  typename evaluated_type_t<std::remove_cvref_t<R>>;
} && std::same_as<evaluated_type_t<std::remove_cvref_t<R>>, Poly<Torus, N>>;

// A polynomial multiplication scheme: PolyMul::multiply(lhs, rhs) is the
// negacyclic product lhs * rhs mod (X^N + 1). A replacement (e.g.
// NTT-based) only needs a static multiply returning Poly<Torus, N>.
template <typename PolyMul, typename Torus, uint32_t N>
concept poly_mul_concept =
    requires(const Poly<UInt, N>& lhs, const Poly<Torus, N>& rhs) {
      { PolyMul::multiply(lhs, rhs) } -> poly_product_concept<Torus, N>;
    };

// Direct O(N^2) evaluation. Returns the convolution expression, so += into a
// Poly accumulates it with no temporary.
struct SchoolbookPolyMul {
  template <typename Lhs, typename Rhs>
  static auto multiply(const Lhs& lhs, const Rhs& rhs) {
    return SchoolbookPolyMulExpr<Lhs, Rhs>(lhs, rhs);
  }
};

#endif  // ALGEBRA_POLY_MUL_HPP
