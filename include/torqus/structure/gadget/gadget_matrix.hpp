// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_STRUCTURE_GADGET_GADGET_MATRIX_HPP
#define TORQUS_STRUCTURE_GADGET_GADGET_MATRIX_HPP

#include <bit>
#include <concepts>
#include <cstddef>
#include <cstdint>
#include <type_traits>

#include "torqus/primitive/concept/torus.hpp"

namespace torqus::gadget {

// 1 / B^(j + 1) on the torus, entry j of the gadget vector of base B: 1
// shifted left by qbit - Bbit * (j + 1), B = 2^Bbit. The caller checks that
// Bbit * (j + 1) <= qbit, which makes the shift exact. The shift is done in
// at least unsigned int, so a word narrower than int is not promoted to int.
template <torus_concept Torus, uint32_t B>
Torus entry(size_t j) {
  constexpr uint32_t Bbit = std::bit_width(B - 1);
  using Wide = std::common_type_t<typename Torus::raw_value_type, unsigned int>;
  return Torus(Wide{1} << (Torus::qbit - Bbit * (j + 1)));
}

// G, the gadget matrix of base B, for ct += mu * gadget::matrix<B> on a
// TRGSW (see trgsw.hpp).
template <uint32_t B>
struct Matrix {};

template <uint32_t B>
inline constexpr Matrix<B> matrix{};

// mu * G.
template <uint32_t B, std::unsigned_integral Word>
struct Multiple {
  Word mu;
};

template <uint32_t B, std::unsigned_integral Word>
constexpr Multiple<B, Word> operator*(Word mu, Matrix<B> /*g*/) {
  return {mu};
}

}  // namespace torqus::gadget

#endif  // TORQUS_STRUCTURE_GADGET_GADGET_MATRIX_HPP
