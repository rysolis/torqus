// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_ENCRYPTOR_HPP
#define TORQUS_ENCRYPTOR_HPP

#include <concepts>
#include <cstdint>
#include <functional>
#include <random>
#include <type_traits>
#include <utility>

#include "torqus/cipher/dial.hpp"
#include "torqus/cryptor.hpp"
#include "torqus/cryptor/traits.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/structure/key/public_key.hpp"

namespace torqus {

// Encryptor encrypts under a key, drawing its randomness from Engine. Key is
// a SecretKey or a PublicKey; both take the same encrypt() calls, and only a
// SecretKey can also decrypt (see torqus/decryptor.hpp).
//
//   Encryptor encryptor(secret_key, eng);
//   Cipher<Lwe> ct = encryptor.encrypt(Dial<4>(true));
template <typename Key, typename Engine>
class Encryptor;

template <typename Params, typename Engine>
  requires std::uniform_random_bit_generator<Engine>
class Encryptor<SecretKey<Params>, Engine> {
 private:
  using cryptor_type = Cryptor<Params, Engine>;

 public:
  using params_type = Params;

  Encryptor(const SecretKey<Params>& key, Engine& eng)
      : cryptor_(key.holder().shared_get(), eng) {}

  template <typename Plaintext>
  ciphertext_t<cryptor_type, Plaintext> encrypt(const Plaintext& pt) {
    return cryptor_.encrypt(pt);
  }

  // Encrypts the Torus value at dial's tick (see torqus/cipher/dial.hpp). Only
  // an Encryptor whose plaintext is a Torus value (the Lwe side) takes a Dial.
  template <uint32_t Resolution, typename Torus = typename Params::torus_type>
  ciphertext_t<cryptor_type, Torus> encrypt(Dial<Resolution> dial) {
    return encrypt(to_torus<Torus>(dial));
  }

 private:
  cryptor_type cryptor_;
};

// Encrypts under the secret a PublicKey's samples were generated from,
// without that secret: a random subset of the samples (still an encryption
// of zero) with the message folded into the phase. A TRGSW message needs a
// gadget-scaled fold instead -- see trgsw::public_encrypt
// (cryptor/detail/trgsw_cryptor.hpp).
template <typename Ciphertext, uint32_t PkSamples, typename Engine>
  requires std::uniform_random_bit_generator<Engine>
class Encryptor<PublicKey<Ciphertext, PkSamples>, Engine> {
 public:
  using key_type = PublicKey<Ciphertext, PkSamples>;

  Encryptor(key_type key, Engine& eng) : key_(std::move(key)), eng_(eng) {}

  template <typename Plaintext>
    requires requires(Ciphertext ct, const Plaintext& message) {
      ct.b() += message;
    }
  Ciphertext encrypt(const Plaintext& message) {
    std::bernoulli_distribution dist(0.5);
    Ciphertext ct;
    for (uint32_t i = 0; i < PkSamples; ++i) {
      if (dist(eng_.get())) {
        ct += key_[i];
      }
    }
    ct.b() += message;
    return ct;
  }

  // Encrypts the Torus value at dial's tick (see torqus/cipher/dial.hpp).
  template <uint32_t Resolution>
  Ciphertext encrypt(Dial<Resolution> dial) {
    using Torus =
        std::remove_cvref_t<decltype(std::declval<const Ciphertext&>().b())>;
    return encrypt(to_torus<Torus>(dial));
  }

 private:
  key_type key_;
  std::reference_wrapper<Engine> eng_;
};

template <typename Params, typename Engine>
Encryptor(const SecretKey<Params>&, Engine&)
    -> Encryptor<SecretKey<Params>, Engine>;

template <typename Ciphertext, uint32_t PkSamples, typename Engine>
Encryptor(const PublicKey<Ciphertext, PkSamples>&, Engine&)
    -> Encryptor<PublicKey<Ciphertext, PkSamples>, Engine>;

}  // namespace torqus

#endif  // TORQUS_ENCRYPTOR_HPP
