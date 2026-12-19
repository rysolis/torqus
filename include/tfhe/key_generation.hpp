// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_KEY_GENERATION_HPP
#define TFHE_KEY_GENERATION_HPP

#include <concepts>
#include <cstdint>
#include <random>
#include <utility>

#include "tfhe/cryptor.hpp"
#include "tfhe/cryptor/traits.hpp"
#include "tfhe/encryptor.hpp"
#include "tfhe/feature.hpp"
#include "tfhe/params.hpp"
#include "tfhe/secret_key.hpp"
#include "tfhe/structure/key/bootstrap_key.hpp"
#include "tfhe/structure/key/eval_key.hpp"
#include "tfhe/structure/key/key_switch_key.hpp"
#include "tfhe/structure/key/public_key.hpp"
#include "tfhe/utility/analysis/tracker_if.hpp"

// Generates the bootstrap key: lwe_key's secret, encrypted bit by bit under
// rlwe_key as TRGSW ciphertexts.
template <typename Lwe, typename Rlwe, typename Decomp, typename... Feature,
          typename LweParams, typename RlweParams, typename Engine>
  requires tlwe_concept<Lwe> && decompose_concept<Decomp> &&
           (SecretKey<LweParams>::secret_length == Lwe::n) &&
           std::uniform_random_bit_generator<Engine>
auto generate_bootstrap_key(const SecretKey<LweParams>& lwe_key,
                            const SecretKey<RlweParams>& rlwe_key, Engine& eng)
    -> BootstrapKey<typename Rlwe::torus_type, Rlwe::N, Decomp::l, Lwe::n> {
  Cryptor<RlweParams, Engine> cryptor(rlwe_key.holder().shared_get(), eng);
  auto bk =
      bootstrap_key::generate<Lwe, Rlwe, Decomp>(cryptor, lwe_key.secret());
  if constexpr ((std::same_as<Tracking, Feature> || ...)) {
    get_key_noise_tracker_if()->update(bk, fresh_noise_bound<RlweParams>());
    get_key_variance_tracker_if()->update(
        bk, alpha_of<RlweParams>::value * alpha_of<RlweParams>::value);
  }
  return bk;
}

// Generates the key-switching key from src_key's secret to dst_key's:
// src_key's secret, encrypted digit by digit under dst_key.
template <typename SrcLwe, typename DstLwe, typename Kst, typename... Feature,
          typename SrcParams, typename DstParams, typename Engine>
  requires tlwe_concept<SrcLwe> && tlwe_concept<DstLwe> && kst_concept<Kst> &&
           (SecretKey<SrcParams>::secret_length == SrcLwe::n) &&
           std::uniform_random_bit_generator<Engine>
auto generate_key_switch_key(const SecretKey<SrcParams>& src_key,
                             const SecretKey<DstParams>& dst_key, Engine& eng)
    -> KeySwitchKey<typename DstLwe::torus_type, DstLwe::n, Kst::t, SrcLwe::n> {
  Cryptor<DstParams, Engine> cryptor(dst_key.holder().shared_get(), eng);
  auto ksk =
      key_switch_key::generate<SrcLwe, DstLwe, Kst>(cryptor, src_key.secret());
  if constexpr ((std::same_as<Tracking, Feature> || ...)) {
    get_key_noise_tracker_if()->update(ksk, fresh_noise_bound<DstParams>());
    get_key_variance_tracker_if()->update(
        ksk, alpha_of<DstParams>::value * alpha_of<DstParams>::value);
  }
  return ksk;
}

// Generates a public key of PkSamples fresh encryptions of zero under key --
// an Encryptor built from it encrypts under key's secret without seeing it.
// Plaintext picks the samples' shape, as for Encryptor::encrypt: Torus for
// an Lwe-side secret, Poly<Torus,N> or Poly<UInt,N> (Trlwe- or Trgsw-shaped)
// for an Rlwe-side one.
template <typename Plaintext, uint32_t PkSamples, typename... Feature,
          typename Params, typename Engine>
  requires std::uniform_random_bit_generator<Engine>
auto generate_public_key(const SecretKey<Params>& key, Engine& eng) {
  Encryptor<SecretKey<Params>, Engine, Feature...> encryptor(key, eng);
  using Ciphertext = decltype(encryptor.encrypt(std::declval<Plaintext>()));
  PublicKey<Ciphertext, PkSamples> pk;
  for (uint32_t i = 0; i < PkSamples; ++i) {
    pk[i] = encryptor.encrypt(Plaintext{});
  }
  return pk;
}

// The keys generate_keys makes: the secret key, and the EvalKey the gates
// run with.
template <typename Lwe, typename Rlwe, typename Decomp, typename Kst>
struct Keys {
  SecretKey<Lwe> secret_key;
  EvalKey<Lwe, Rlwe, Decomp, Kst> eval_key;
};

// Generates a fresh Lwe secret key and the EvalKey for it. The bootstrap key
// and the key-switching key also need a secret key on the Rlwe side; it is
// generated here and wiped once they are made.
//
//   auto [secret_key, eval_key] = generate_keys<Lwe, Rlwe, Decomp, Kst>(eng);
template <typename Lwe, typename Rlwe, typename Decomp, typename Kst,
          typename... Feature, typename Engine>
  requires std::uniform_random_bit_generator<Engine>
Keys<Lwe, Rlwe, Decomp, Kst> generate_keys(Engine& eng) {
  SecretKey<Lwe> secret_key(eng);
  SecretKey<ParamsPack<Rlwe, Decomp>> rlwe_key(eng);
  auto bk = generate_bootstrap_key<Lwe, Rlwe, Decomp, Feature...>(
      secret_key, rlwe_key, eng);
  auto ksk = generate_key_switch_key<ExtractedLwe<Rlwe>, Lwe, Kst, Feature...>(
      rlwe_key, secret_key, eng);
  return {std::move(secret_key),
          EvalKey<Lwe, Rlwe, Decomp, Kst>(std::move(bk), std::move(ksk))};
}

#endif  // TFHE_KEY_GENERATION_HPP
