// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_SERIALIZE_TLWE_HPP
#define TORQUS_SERIALIZE_TLWE_HPP

#include "torqus/serialize/serde.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"

namespace torqus::serialize {

template <typename Torus, uint32_t n>
struct Serde<TLWE<Torus, n>> {
  static constexpr std::size_t byte_size() {
    return Serde<Vector<Torus, n>>::byte_size() + Serde<Torus>::byte_size();
  }
  static constexpr auto descriptor() {
    return detail::concat(detail::head(TypeTag::Tlwe, n),
                          Serde<Torus>::descriptor());
  }

  static void serialize(Writer& w, const TLWE<Torus, n>& ct) {
    Serde<Vector<Torus, n>>::serialize(w, ct.a());
    Serde<Torus>::serialize(w, ct.b());
  }

  static TLWE<Torus, n> deserialize(Reader& r) {
    TLWE<Torus, n> ct;
    ct.a() = Serde<Vector<Torus, n>>::deserialize(r);
    ct.b() = Serde<Torus>::deserialize(r);
    return ct;
  }
};

}  // namespace torqus::serialize

#endif  // TORQUS_SERIALIZE_TLWE_HPP
