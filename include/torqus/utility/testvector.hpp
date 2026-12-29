// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_UTILITY_TESTVECTOR_HPP
#define TORQUS_UTILITY_TESTVECTOR_HPP

#include <cstdint>

#include "torqus/primitive/concept/torus.hpp"

#include "torqus/algebra/poly.hpp"

namespace torqus::testvector {

// -c + -cx + -cx^2 + ... + cx^{N/2} + cx^{N/2+1} + ...
// TODO: use MessageCodec once it exists, instead of hardcoding this encoding.
template <torus_concept Torus, uint32_t N>
Poly<Torus, N> generate(Torus c) {
  return Poly<Torus, N>([c](uint32_t i) {
    if (i >= (N / 2)) {
      return c;
    } else {
      return -c;
    }
  });
}

}  // namespace torqus::testvector

#endif  // TORQUS_UTILITY_TESTVECTOR_HPP