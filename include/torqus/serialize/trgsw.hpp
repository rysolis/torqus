// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_SERIALIZE_TRGSW_HPP
#define TORQUS_SERIALIZE_TRGSW_HPP

#include <cstddef>
#include <cstdint>

#include "torqus/algebra/poly_mul.hpp"

#include "torqus/serialize/serde.hpp"
#include "torqus/serialize/trlwe.hpp"
#include "torqus/structure/ciphertext/trgsw.hpp"

namespace torqus::serialize {

template <typename Torus, uint32_t N, uint32_t l>
struct Serde<TRGSW<Torus, N, l>> {
  static constexpr std::size_t byte_size() {
    return 2 * l * Serde<TRLWE<Torus, N>>::byte_size();
  }
  static constexpr auto descriptor() {
    return detail::concat(detail::head(TypeTag::Trgsw, N, l),
                          Serde<Torus>::descriptor());
  }

  static void serialize(Writer& w, const TRGSW<Torus, N, l>& key) {
    for (uint32_t i = 0; i < key.level(); ++i) {
      Serde<TRLWE<Torus, N>>::serialize(w, key[i]);
    }
  }

  static TRGSW<Torus, N, l> deserialize(Reader& r) {
    TRGSW<Torus, N, l> key;
    for (uint32_t i = 0; i < key.level(); ++i) {
      key[i] = Serde<TRLWE<Torus, N>>::deserialize(r);
    }
    return key;
  }
};

// A TRGSW for a PolyMul that transforms polynomials (see
// bootstrap_key::prepare): each row's a and b through the transformed
// polynomial's Serde, in the same order as above. That Serde is written
// alongside the transformed polynomial type, by whoever defines it.
template <typename Torus, uint32_t N, uint32_t l, typename PolyMul>
  requires poly_mul_traits<PolyMul>::template
transforms<Poly<Torus, N>> struct Serde<TRGSW<Torus, N, l, PolyMul>> {
  using RowPoly =
      typename poly_mul_traits<PolyMul>::template transformed_type<Torus, N>;

  static constexpr std::size_t byte_size() {
    return 2 * 2 * l * Serde<RowPoly>::byte_size();
  }
  static constexpr auto descriptor() {
    return detail::concat(detail::head(TypeTag::Trgsw, N, l),
                          Serde<RowPoly>::descriptor());
  }

  static void serialize(Writer& w, const TRGSW<Torus, N, l, PolyMul>& key) {
    for (uint32_t i = 0; i < key.level(); ++i) {
      Serde<RowPoly>::serialize(w, key[i].a());
      Serde<RowPoly>::serialize(w, key[i].b());
    }
  }

  static TRGSW<Torus, N, l, PolyMul> deserialize(Reader& r) {
    TRGSW<Torus, N, l, PolyMul> key;
    for (uint32_t i = 0; i < key.level(); ++i) {
      key[i].a() = Serde<RowPoly>::deserialize(r);
      key[i].b() = Serde<RowPoly>::deserialize(r);
    }
    return key;
  }
};

}  // namespace torqus::serialize

#endif  // TORQUS_SERIALIZE_TRGSW_HPP
