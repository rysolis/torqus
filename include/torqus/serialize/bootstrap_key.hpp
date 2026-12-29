// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_SERIALIZE_BOOTSTRAP_KEY_HPP
#define TORQUS_SERIALIZE_BOOTSTRAP_KEY_HPP

#include <cstddef>
#include <cstdint>

#include "torqus/algebra/poly_mul.hpp"

#include "torqus/serialize/serde.hpp"
#include "torqus/serialize/trgsw.hpp"
#include "torqus/structure/key/bootstrap_key.hpp"

namespace torqus::serialize {

template <typename Torus, uint32_t N, uint32_t l, uint32_t n>
struct Serde<BootstrapKey<Torus, N, l, n>> {
  static constexpr std::size_t byte_size() {
    return n * Serde<TRGSW<Torus, N, l>>::byte_size();
  }
  static constexpr auto descriptor() {
    return detail::concat(detail::head(TypeTag::BootstrapKey, N, l, n),
                          Serde<Torus>::descriptor());
  }

  static void serialize(Writer& w, const BootstrapKey<Torus, N, l, n>& key) {
    for (uint32_t i = 0; i < n; ++i) {
      Serde<TRGSW<Torus, N, l>>::serialize(w, key[i]);
    }
  }

  static BootstrapKey<Torus, N, l, n> deserialize(Reader& r) {
    BootstrapKey<Torus, N, l, n> key;
    for (uint32_t i = 0; i < n; ++i) {
      key[i] = Serde<TRGSW<Torus, N, l>>::deserialize(r);
    }
    return key;
  }
};

// A bootstrap key for a PolyMul that transforms polynomials (see
// bootstrap_key::prepare): the n TRGSWs back to back, as above. Its
// descriptor ends with the transformed polynomial's, so an envelope tells
// it from the key as generated.
template <typename Torus, uint32_t N, uint32_t l, uint32_t n, typename PolyMul>
  requires poly_mul_traits<PolyMul>::template
transforms<Poly<Torus, N>> struct Serde<BootstrapKey<Torus, N, l, n, PolyMul>> {
  using Trgsw = TRGSW<Torus, N, l, PolyMul>;

  static constexpr std::size_t byte_size() {
    return n * Serde<Trgsw>::byte_size();
  }
  static constexpr auto descriptor() {
    return detail::concat(
        detail::head(TypeTag::BootstrapKey, N, l, n),
        Serde<typename poly_mul_traits<PolyMul>::template transformed_type<
            Torus, N>>::descriptor());
  }

  static void serialize(Writer& w,
                        const BootstrapKey<Torus, N, l, n, PolyMul>& key) {
    for (uint32_t i = 0; i < n; ++i) {
      Serde<Trgsw>::serialize(w, key[i]);
    }
  }

  static BootstrapKey<Torus, N, l, n, PolyMul> deserialize(Reader& r) {
    BootstrapKey<Torus, N, l, n, PolyMul> key;
    for (uint32_t i = 0; i < n; ++i) {
      key[i] = Serde<Trgsw>::deserialize(r);
    }
    return key;
  }
};

}  // namespace torqus::serialize

#endif  // TORQUS_SERIALIZE_BOOTSTRAP_KEY_HPP
