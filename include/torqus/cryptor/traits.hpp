// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_CRYPTOR_TRAITS_HPP
#define TORQUS_CRYPTOR_TRAITS_HPP

#include <utility>

#include "torqus/cryptor/concepts.hpp"

namespace torqus {

// Named aliases for encrypt()/decrypt()'s otherwise-opaque `auto` return
// types, so callers can name "the ciphertext type this Enc produces for a
// given Plaintext" (and vice versa) without tracing the dispatch above.
// Generic over any encryptor-shaped type, not just Cryptor itself --
// SecretKey forwards to these too (see secret_key.hpp).
template <typename Enc, typename Plaintext>
  requires encryptable_concept<Enc, Plaintext>
using ciphertext_t =
    decltype(std::declval<Enc&>().encrypt(std::declval<const Plaintext&>()));

template <typename Enc, typename Ciphertext>
  requires decryptable_concept<Enc, Ciphertext>
using plaintext_t =
    decltype(std::declval<Enc&>().decrypt(std::declval<const Ciphertext&>()));

}  // namespace torqus

#endif  // TORQUS_CRYPTOR_TRAITS_HPP