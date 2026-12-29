// Copyright 2026, EmotionX Inc.
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_OPERATION_LEVELED_SAMPLE_EXTRACT_HPP
#define TORQUS_OPERATION_LEVELED_SAMPLE_EXTRACT_HPP

#include <cstddef>
#include <cstdint>
#include <stdexcept>

#include "torqus/primitive/concept/torus.hpp"

#include "torqus/concept/tfhe.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"

namespace torqus::leveled {

template <tlwe_concept Lwe, trlwe_concept Rlwe>
class SampleExtract {
 public:
  static constexpr uint32_t N = Rlwe::N;

  template <torus_concept Torus>
  static TLWE<Torus, N> exec_impl(const TRLWE<Torus, N>& trlwe, size_t p) {
    if (p >= N) {
      throw std::out_of_range("SampleExtract: p is not below N");
    }
    TLWE<Torus, N> tlwe([&trlwe, p](std::size_t i) {
      if (i <= p) {
        return static_cast<Torus>(trlwe.a()[p - i]);
      } else {
        return -static_cast<Torus>(trlwe.a()[N + p - i]);
      }
    });
    tlwe.b() = static_cast<Torus>(trlwe.b()[p]);
    return tlwe;
  }
};

}  // namespace torqus::leveled

#endif  // TORQUS_OPERATION_LEVELED_SAMPLE_EXTRACT_HPP