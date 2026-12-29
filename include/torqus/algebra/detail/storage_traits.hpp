// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_ALGEBRA_DETAIL_STORAGE_TRAITS_HPP
#define TORQUS_ALGEBRA_DETAIL_STORAGE_TRAITS_HPP

#include <concepts>
#include <type_traits>

#include "torqus/primitive/concept/primitive.hpp"

namespace torqus {

// storage_traits<T> is only defined for primitive_concept T exposing a
// raw_value_type -- the numeric types (ModTorus, ModInt, UInt, ...)
// Vector<T,Size>/Poly<T,Size>'s flat-buffer storage is built for.
// Composite/aggregate T (TLWE, TRLWE, Cipher, ...) has no specialization
// here and so can't be a Vector<T,Size> element -- use std::vector<T>
// for those instead (see e.g. trgsw.hpp's own trlwe_rows_).
//
// The buffer holds every element as the raw value T itself holds (for
// ModInt<P>, one below P): store reduces a value once, when it is written,
// so load reads it back without reducing it again.
template <typename T, typename = void>
struct storage_traits;

template <primitive_concept T>
struct storage_traits<T, std::void_t<typename T::raw_value_type>> {
  using value_type = T;
  using raw_value_type = typename T::raw_value_type;
  static constexpr bool use_proxy = !std::same_as<T, raw_value_type>;

  template <typename U>
  static constexpr raw_value_type store(const U& v) noexcept {
    if constexpr (std::same_as<U, T>) {
      return static_cast<raw_value_type>(v);
    } else {
      return static_cast<raw_value_type>(static_cast<T>(v));
    }
  }

  static constexpr T load(raw_value_type raw) noexcept {
    if constexpr (requires { T::from_reduced(raw); }) {
      return T::from_reduced(raw);
    } else {
      return static_cast<T>(raw);
    }
  }
};

}  // namespace torqus

#endif  // TORQUS_ALGEBRA_DETAIL_STORAGE_TRAITS_HPP
