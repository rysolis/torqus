// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_SERIALIZE_TRLWE_HPP
#define TORQUS_SERIALIZE_TRLWE_HPP

#include "torqus/serialize/serde.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"

namespace torqus::serialize {

template <typename Torus, uint32_t N>
struct Serde<TRLWE<Torus, N>> {
  static constexpr std::size_t byte_size() {
    return 2 * Serde<Poly<Torus, N>>::byte_size();
  }
  static constexpr auto descriptor() {
    return detail::concat(detail::head(TypeTag::Trlwe, N),
                          Serde<Torus>::descriptor());
  }

  static void serialize(Writer& w, const TRLWE<Torus, N>& ct) {
    Serde<Poly<Torus, N>>::serialize(w, ct.a());
    Serde<Poly<Torus, N>>::serialize(w, ct.b());
  }

  static TRLWE<Torus, N> deserialize(Reader& r) {
    Poly<Torus, N> a = Serde<Poly<Torus, N>>::deserialize(r);
    Poly<Torus, N> b = Serde<Poly<Torus, N>>::deserialize(r);
    return TRLWE<Torus, N>(a, b);
  }
};

}  // namespace torqus::serialize

#endif  // TORQUS_SERIALIZE_TRLWE_HPP
