// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_SERIALIZE_PUBLIC_KEY_HPP
#define TORQUS_SERIALIZE_PUBLIC_KEY_HPP

#include "torqus/serialize/serde.hpp"
#include "torqus/structure/key/public_key.hpp"

namespace torqus::serialize {

// Serde<Ciphertext> must already be visible at the instantiation site --
// serialize/tlwe.hpp, serialize/trlwe.hpp or serialize/trgsw.hpp, matching
// whichever shape PublicKey's own samples are (see public_key.hpp).
template <typename Ciphertext, uint32_t PkSamples>
struct Serde<PublicKey<Ciphertext, PkSamples>> {
  static constexpr std::size_t byte_size() {
    return PkSamples * Serde<Ciphertext>::byte_size();
  }
  static constexpr auto descriptor() {
    return detail::concat(detail::head(TypeTag::PublicKey, PkSamples),
                          Serde<Ciphertext>::descriptor());
  }

  static void serialize(Writer& w,
                        const PublicKey<Ciphertext, PkSamples>& key) {
    for (uint32_t i = 0; i < PkSamples; ++i) {
      Serde<Ciphertext>::serialize(w, key[i]);
    }
  }

  static PublicKey<Ciphertext, PkSamples> deserialize(Reader& r) {
    PublicKey<Ciphertext, PkSamples> key;
    for (uint32_t i = 0; i < PkSamples; ++i) {
      key[i] = Serde<Ciphertext>::deserialize(r);
    }
    return key;
  }
};

}  // namespace torqus::serialize

#endif  // TORQUS_SERIALIZE_PUBLIC_KEY_HPP
