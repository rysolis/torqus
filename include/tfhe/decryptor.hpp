// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_DECRYPTOR_HPP
#define TFHE_DECRYPTOR_HPP

#include <concepts>
#include <memory>

#include "primitive/uint.hpp"

#include "algebra/poly.hpp"

#include "tfhe/concept/tfhe.hpp"
#include "tfhe/cryptor/detail/tlwe_cryptor.hpp"
#include "tfhe/cryptor/detail/trlwe_cryptor.hpp"
#include "tfhe/secret_key.hpp"
#include "tfhe/structure/ciphertext/tlwe.hpp"
#include "tfhe/structure/ciphertext/trlwe.hpp"

// Decryptor decrypts under a SecretKey.
//
// The decrypted value still carries the ciphertext's noise. Keep it with the
// secret key's holder: the noise reveals a linear equation in the secret key,
// and enough of them give the key away. Read the tick through a Dial (see
// tfhe/cipher/dial.hpp) and share only that.
//
//   Decryptor decryptor(secret_key);
//   uint32_t tick = Dial<4>(decryptor.decrypt(ct)).index();
template <typename Params>
class Decryptor {
 public:
  using params_type = Params;
  using Torus = Params::torus_type;

  explicit Decryptor(const SecretKey<Params>& key)
      : secret_(key.holder().shared_get()) {}

  template <typename Ciphertext>
    requires(tlwe_concept<Params> &&
             std::same_as<Ciphertext, TLWE<Torus, Params::n>>)
  auto decrypt(const Ciphertext& ct) const {
    return tlwe::decrypt<Params>(secret_, ct);
  }

  template <typename Ciphertext>
    requires(trlwe_concept<Params> &&
             std::same_as<Ciphertext, TRLWE<Torus, Params::N>>)
  auto decrypt(const Ciphertext& ct) const {
    return trlwe::decrypt<Params>(secret_, ct);
  }

  // Decrypts a TLWE ciphertext sample-extracted from an RLWE ciphertext,
  // still under the RLWE secret's own coefficients.
  template <typename Ciphertext>
    requires(trlwe_concept<Params> &&
             std::same_as<Ciphertext, TLWE<Torus, Params::N>>)
  auto decrypt(const Ciphertext& ct) const {
    return trlwe::decrypt<Params>(secret_, ct);
  }

 private:
  std::shared_ptr<UInt::raw_value_type[]> secret_;
};

template <typename Params>
Decryptor(const SecretKey<Params>&) -> Decryptor<Params>;

#endif  // TFHE_DECRYPTOR_HPP
