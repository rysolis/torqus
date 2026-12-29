// Copyright 2026, Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_OPERATION_LEVELED_ADD_HPP
#define TORQUS_OPERATION_LEVELED_ADD_HPP

#include "torqus/concept/tfhe.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"

namespace torqus::leveled {

template <typename Params>
class Add;

template <trlwe_concept Params>
class Add<Params> {
 public:
  using Torus = typename Params::torus_type;
  static constexpr uint32_t N = Params::N;

  static TRLWE<Torus, N> exec_impl(const TRLWE<Torus, N>& lhs,
                                   const TRLWE<Torus, N>& rhs) {
    TRLWE<Torus, N> result(lhs);
    return result += rhs;
  }

  static TLWE<Torus, N> exec_impl(const TLWE<Torus, N>& lhs,
                                  const TLWE<Torus, N>& rhs) {
    TLWE<Torus, N> result(lhs);
    return result += rhs;
  }
};

template <tlwe_concept Params>
class Add<Params> {
 public:
  using Torus = typename Params::torus_type;
  static constexpr uint32_t n = Params::n;

  static TLWE<Torus, n> exec_impl(const TLWE<Torus, n>& lhs,
                                  const TLWE<Torus, n>& rhs) {
    TLWE<Torus, n> result(lhs);
    return result += rhs;
  }
};

}  // namespace torqus::leveled

#endif  // TORQUS_OPERATION_LEVELED_ADD_HPP