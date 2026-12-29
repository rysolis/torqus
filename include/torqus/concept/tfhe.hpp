// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_CONCEPT_TFHE_HPP
#define TORQUS_CONCEPT_TFHE_HPP

#include <bit>
#include <concepts>
#include <cstdint>

namespace torqus {

template <typename T>
concept tlwe_concept = requires {
  typename T::torus_type;
  { T::n } -> std::convertible_to<uint32_t>;
};

template <typename T>
concept trlwe_concept = requires {
  typename T::torus_type;
  { T::N } -> std::convertible_to<uint32_t>;
};

// A gadget digit is read off as a bit field of width bit_width(B - 1), so
// the base must be a power of two, at least 2.
template <typename T>
concept decompose_concept = requires {
  { T::B } -> std::convertible_to<uint32_t>;
  { T::l } -> std::convertible_to<uint32_t>;
} && std::has_single_bit(static_cast<uint32_t>(T::B)) && (T::B >= 2);

template <typename T>
concept kst_concept = requires {
  { T::K } -> std::convertible_to<uint32_t>;
  { T::t } -> std::convertible_to<uint32_t>;
} && std::has_single_bit(static_cast<uint32_t>(T::K)) && (T::K >= 2);

}  // namespace torqus

#endif  // TORQUS_CONCEPT_TFHE_HPP