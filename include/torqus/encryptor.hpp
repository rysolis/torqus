// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_ENCRYPTOR_HPP
#define TORQUS_ENCRYPTOR_HPP

#include <concepts>
#include <cstdint>
#include <functional>
#include <memory>
#include <random>
#include <stdexcept>
#include <utility>

#include "torqus/primitive/concept/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/cipher/dial.hpp"
#include "torqus/cryptor.hpp"
#include "torqus/cryptor/traits.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"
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
      : cryptor_(key.buffer().shared(), eng) {}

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
// without that secret: the sum of a uniformly chosen subset of the samples
// (still an encryption of zero) with the message added to b(). Each sample is
// multiplied by its 0 or 1 and added, so the running time does not depend on
// which samples are chosen.
//
// The PublicKey is held through a shared_ptr: copies of an Encryptor, and
// Encryptors built from one shared_ptr (e.g. one per thread, each with its
// own Engine), share it. A PublicKey passed by value is copied unless it is
// passed by std::move.
template <torus_concept Torus, uint32_t n, uint32_t PkSamples, typename Engine>
  requires std::uniform_random_bit_generator<Engine>
class Encryptor<PublicKey<TLWE<Torus, n>, PkSamples>, Engine> {
  static_assert(PkSamples >= min_public_key_samples<Torus, n>,
                "PkSamples is below min_public_key_samples "
                "(torqus/structure/key/public_key.hpp)");

 public:
  using key_type = PublicKey<TLWE<Torus, n>, PkSamples>;

  Encryptor(key_type key, Engine& eng)
      : key_(std::make_shared<const key_type>(std::move(key))), eng_(eng) {}

  Encryptor(std::shared_ptr<const key_type> key, Engine& eng)
      : key_(checked(std::move(key))), eng_(eng) {}

  TLWE<Torus, n> encrypt(const Torus& message) {
    std::uniform_int_distribution<uint32_t> bit(0, 1);
    const key_type& key = *key_;
    TLWE<Torus, n> ct;
    // Each sample times its bit is added into ct itself: bit * key[i] would
    // leave the picked samples in temporaries freed without wiping, and with
    // the public key they give the message away.
    for (uint32_t i = 0; i < PkSamples; ++i) {
      const auto pick = static_cast<uint_for_t<Torus>>(bit(eng_.get()));
      const TLWE<Torus, n>& sample = key[i];
      for (uint32_t j = 0; j < n; ++j) {
        ct.a()[j] = static_cast<Torus>(ct.a()[j]) + pick * sample.a()[j];
      }
      ct.b() += pick * sample.b();
    }
    ct.b() += message;
    return ct;
  }

  // Encrypts the Torus value at dial's tick (see torqus/cipher/dial.hpp).
  template <uint32_t Resolution>
  TLWE<Torus, n> encrypt(Dial<Resolution> dial) {
    return encrypt(to_torus<Torus>(dial));
  }

 private:
  static std::shared_ptr<const key_type> checked(
      std::shared_ptr<const key_type> key) {
    if (!key) {
      throw std::invalid_argument("Encryptor: null PublicKey");
    }
    return key;
  }

  std::shared_ptr<const key_type> key_;
  std::reference_wrapper<Engine> eng_;
};

template <typename Params, typename Engine>
Encryptor(const SecretKey<Params>&, Engine&)
    -> Encryptor<SecretKey<Params>, Engine>;

template <torus_concept Torus, uint32_t n, uint32_t PkSamples, typename Engine>
Encryptor(const PublicKey<TLWE<Torus, n>, PkSamples>&, Engine&)
    -> Encryptor<PublicKey<TLWE<Torus, n>, PkSamples>, Engine>;

template <torus_concept Torus, uint32_t n, uint32_t PkSamples, typename Engine>
Encryptor(std::shared_ptr<const PublicKey<TLWE<Torus, n>, PkSamples>>, Engine&)
    -> Encryptor<PublicKey<TLWE<Torus, n>, PkSamples>, Engine>;

}  // namespace torqus

#endif  // TORQUS_ENCRYPTOR_HPP
