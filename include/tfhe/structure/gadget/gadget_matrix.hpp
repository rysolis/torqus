// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_GADGET_MATRIX_HPP
#define TFHE_GADGET_MATRIX_HPP

#include <concepts>
#include <cstddef>
#include <cstdint>
#include <type_traits>

#include "primitive/concept/torus.hpp"

namespace gadget {

// mu / B^(j + 1) on the torus, B = 2^Bbit: entry j of the gadget vector
// times mu, mu shifted left by qbit - Bbit * (j + 1). The caller checks that
// Bbit * (j + 1) <= qbit, which makes the shift exact. The shift is done in
// at least unsigned int, so a word narrower than int is not promoted to int.
template <torus_concept Torus, uint32_t Bbit>
Torus entry_multiple(typename Torus::raw_value_type mu, size_t j) {
  using Wide = std::common_type_t<typename Torus::raw_value_type, unsigned int>;
  return Torus(static_cast<Wide>(mu) << (Torus::qbit - Bbit * (j + 1)));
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

}  // namespace gadget

#endif  // TFHE_GADGET_MATRIX_HPP
