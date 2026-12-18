// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_PUBLIC_RUNTIME_HPP
#define TFHE_PUBLIC_RUNTIME_HPP

#include <functional>
#include <random>
#include <utility>

#include "tfhe/cipher/dial.hpp"
#include "tfhe/concept/tfhe.hpp"
#include "tfhe/structure/ciphertext/tlwe.hpp"
#include "tfhe/structure/key/public_key.hpp"

// PublicRuntime pairs a PublicKey with the randomness it needs to encrypt --
// the public-key counterpart to Runtime, which instead pairs a secret with
// the randomness it needs to encrypt/decrypt. Unlike Runtime, it never
// touches the secret its PublicKey was generated from (see public_key.hpp),
// so whoever holds one can encrypt without being trusted with that secret.
// The key is owned by value, so a PublicRuntime can be built wherever it's
// used (e.g. by a party that received its PublicKey over the wire from
// whoever generated it), but the engine is borrowed by reference -- exactly
// like Runtime/Cryptor -- so the caller keeps owning and advancing their own
// local generator across every encrypt() call; two PublicRuntimes built from
// the same live eng therefore never replay the same random stream the way
// copying eng by value into each of them would.
template <typename Params, typename Engine, uint32_t PkSamples>
  requires tlwe_concept<Params> && std::uniform_random_bit_generator<Engine>
class PublicRuntime {
 public:
  using params_type = Params;
  using Torus = typename Params::torus_type;
  static constexpr uint32_t n = Params::n;

  PublicRuntime(PublicKey<TLWE<Torus, n>, PkSamples> pk, Engine& eng)
      : pk_(std::move(pk)), eng_(eng) {}

  TLWE<Torus, n> encrypt(const Torus& pt) {
    return public_key::encrypt(pk_, eng_.get(), pt);
  }

  // Encrypts the Torus value at dial's tick (see tfhe/cipher/dial.hpp).
  template <uint32_t Resolution>
  TLWE<Torus, n> encrypt(Dial<Resolution> dial) {
    return encrypt(to_torus<Torus>(dial));
  }

 private:
  PublicKey<TLWE<Torus, n>, PkSamples> pk_;
  std::reference_wrapper<Engine> eng_;
};

#endif  // TFHE_PUBLIC_RUNTIME_HPP
