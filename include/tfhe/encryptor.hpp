// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_ENCRYPTOR_HPP
#define TFHE_ENCRYPTOR_HPP

#include <concepts>
#include <cstdint>
#include <functional>
#include <random>
#include <type_traits>
#include <utility>

#include "tfhe/cipher/dial.hpp"
#include "tfhe/cryptor.hpp"
#include "tfhe/cryptor/traits.hpp"
#include "tfhe/feature.hpp"
#include "tfhe/params.hpp"
#include "tfhe/secret_key.hpp"
#include "tfhe/structure/key/public_key.hpp"
#include "tfhe/utility/analysis/tracker_if.hpp"

// Encryptor encrypts under a key, drawing its randomness from Engine. Key is
// a SecretKey or a PublicKey; both take the same encrypt() calls, and only a
// SecretKey can also decrypt (see tfhe/decryptor.hpp).
//
//   Encryptor encryptor(secret_key, eng);
//   Cipher<Lwe> ct = encryptor.encrypt(Dial<4>(true));
template <typename Key, typename Engine, typename... Feature>
class Encryptor;

template <typename Params, typename Engine, typename... Feature>
  requires std::uniform_random_bit_generator<Engine>
class Encryptor<SecretKey<Params>, Engine, Feature...> {
 private:
  using cryptor_type = Cryptor<Params, Engine>;

 public:
  using params_type = Params;

  Encryptor(const SecretKey<Params>& key, Engine& eng)
      : cryptor_(key.holder().shared_get(), eng) {}

  template <typename Plaintext>
  ciphertext_t<cryptor_type, Plaintext> encrypt(const Plaintext& pt) {
    ciphertext_t<cryptor_type, Plaintext> res = cryptor_.encrypt(pt);
    if constexpr ((std::same_as<Tracking, Feature> || ...)) {
      get_noise_tracker_if()->update(res, fresh_noise_bound<Params>());
      // The real variance behind that same worst-case bound (alpha^2, not
      // the 6-sigma-tail-cutoff bound above it) -- see
      // tfhe/utility/analysis/variance_noise.hpp's VarianceNoisePolicy, the
      // one intended reader.
      get_variance_tracker_if()->update(
          res, alpha_of<Params>::value * alpha_of<Params>::value);
    }
    return res;
  }

  // Encrypts the Torus value at dial's tick (see tfhe/cipher/dial.hpp). Only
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
template <typename Ciphertext, uint32_t PkSamples, typename Engine,
          typename... Feature>
  requires std::uniform_random_bit_generator<Engine>
class Encryptor<PublicKey<Ciphertext, PkSamples>, Engine, Feature...> {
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

  // Encrypts the Torus value at dial's tick (see tfhe/cipher/dial.hpp).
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

#endif  // TFHE_ENCRYPTOR_HPP
