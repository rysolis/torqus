// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_RUNTIME_HPP
#define TFHE_RUNTIME_HPP

#include <memory>
#include <utility>

#include "primitive/concept/torus.hpp"
#include "primitive/uint.hpp"

#include "tfhe/cipher/dial.hpp"
#include "tfhe/cryptor.hpp"
#include "tfhe/cryptor/traits.hpp"
#include "tfhe/feature.hpp"
#include "tfhe/params.hpp"
#include "tfhe/structure/key/bootstrap_key.hpp"
#include "tfhe/structure/key/key_switch_key.hpp"
#include "tfhe/structure/key/public_key.hpp"
#include "tfhe/utility/analysis/tracker_if.hpp"
#include "tfhe/utility/secret_holder.hpp"

template <typename Params>
struct secret_size;

template <tlwe_concept Params>
struct secret_size<Params> {
  static constexpr uint32_t value = Params::n;
};

template <typename Params>
  requires trlwe_concept<Params>
struct secret_size<Params> {
  static constexpr uint32_t value = Params::N;
};

// Runtime owns a Cryptor<Params, Engine> internally -- Cryptor is an
// implementation detail of "how to encrypt/decrypt under these Params and
// this Engine", not something a caller of Runtime should need to know about
// or spell out.
template <typename Params, typename Engine, typename... Feature>
  requires std::uniform_random_bit_generator<Engine>
class Runtime {
 private:
  using cryptor_type = Cryptor<Params, Engine>;

 public:
  using params_type = Params;
  static constexpr uint32_t secret_length = secret_size<params_type>::value;

  Runtime() = default;

  explicit Runtime(Engine& eng) {
    holder_.emplace(eng);
    cryptor_.emplace(holder_->shared_get(), eng);
  }

  // From a saved secret (see serialize/secret.hpp); eng supplies only the
  // encryption randomness.
  Runtime(SecretHolder<secret_length> holder, Engine& eng)
      : holder_(std::move(holder)) {
    cryptor_.emplace(holder_->shared_get(), eng);
  }

  template <typename OtherParams, typename... OtherFeature>
  Runtime(const Runtime<OtherParams, Engine, OtherFeature...>& other,
          Engine& eng)
      : holder_(other.holder()) {
    cryptor_.emplace(holder_->shared_get(), eng);
  }

  // encrypt()/decrypt() here do no more than call through to Cryptor (plus
  // optional noise tracking), so their result types are exactly Cryptor's
  // -- named via the same generic ciphertext_t/plaintext_t used elsewhere
  // (see cryptor/traits.hpp), rather than duplicating the type as a
  // Runtime-local alias.
  //
  // Spelled out explicitly here (rather than auto, as
  // Cryptor's own encrypt()/decrypt() use) because this is the public boundary:
  // callers should be able to name the result type off the signature alone, per
  // the ciphertext_t/plaintext_t comment above, without needing to trace
  // through to Cryptor to find out what auto resolves to.
  template <typename Plaintext>
  ciphertext_t<cryptor_type, Plaintext> encrypt(const Plaintext& pt) {
    ciphertext_t<cryptor_type, Plaintext> res = cryptor().encrypt(pt);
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
  // a Runtime whose plaintext is a Torus value (the Lwe side) takes a Dial.
  template <uint32_t Resolution, typename Torus = typename Params::torus_type>
  ciphertext_t<cryptor_type, Torus> encrypt(Dial<Resolution> dial) {
    return encrypt(to_torus<Torus>(dial));
  }

  // The decrypted value still carries the ciphertext's noise. Keep it with
  // the secret key's holder: the noise reveals a linear equation in the
  // secret key, and enough of them give the key away. Read the tick through a
  // Dial (see tfhe/cipher/dial.hpp) and share only that.
  template <typename Ciphertext>
  plaintext_t<cryptor_type, Ciphertext> decrypt(const Ciphertext& ct) {
    return cryptor().decrypt(ct);
  }

  template <typename Lwe, typename Rlwe, typename Decomp>
    requires tlwe_concept<Lwe> && decompose_concept<Decomp>
  BootstrapKey<typename Rlwe::torus_type, Rlwe::N, Decomp::l, Lwe::n>
  generate_bootstrap_key(const UInt::raw_value_type* secret) {
    auto bk = bootstrap_key::generate<Lwe, Rlwe, Decomp>(cryptor(), secret);
    if constexpr ((std::same_as<Tracking, Feature> || ...)) {
      get_key_noise_tracker_if()->update(bk, fresh_noise_bound<Params>());
      get_key_variance_tracker_if()->update(
          bk, alpha_of<Params>::value * alpha_of<Params>::value);
    }
    return bk;
  }

  template <typename SrcLwe, typename DstLwe, typename Kst>
    requires tlwe_concept<SrcLwe> && tlwe_concept<DstLwe> && kst_concept<Kst>
  KeySwitchKey<typename DstLwe::torus_type, DstLwe::n, Kst::t, SrcLwe::n>
  generate_key_switch_key(const UInt::raw_value_type* secret) {
    auto ksk = key_switch_key::generate<SrcLwe, DstLwe, Kst>(cryptor(), secret);
    if constexpr ((std::same_as<Tracking, Feature> || ...)) {
      // See the matching comment in generate_bootstrap_key above -- same
      // reasoning, using this Runtime's own (destination-side) Params.
      get_key_noise_tracker_if()->update(ksk, fresh_noise_bound<Params>());
      get_key_variance_tracker_if()->update(
          ksk, alpha_of<Params>::value * alpha_of<Params>::value);
    }
    return ksk;
  }

  // Generates a public key of PkSamples fresh encryptions of zero under
  // this Runtime's own secret -- see public_key.hpp for how it lets a
  // caller who never sees that secret encrypt under it anyway. Plaintext
  // picks which of encrypt()'s overloads backs each sample, exactly like
  // encrypt()'s own explicit Plaintext argument -- Torus for an Lwe-side
  // secret, Poly<Torus,N> or Poly<UInt,N> (Trlwe- or Trgsw-shaped,
  // respectively) for an Rlwe-side one.
  template <typename Plaintext, uint32_t PkSamples>
  PublicKey<ciphertext_t<cryptor_type, Plaintext>, PkSamples>
  generate_public_key() {
    using Ciphertext = ciphertext_t<cryptor_type, Plaintext>;
    PublicKey<Ciphertext, PkSamples> pk;
    for (uint32_t i = 0; i < PkSamples; ++i) {
      pk[i] = encrypt(Plaintext{});
    }
    return pk;
  }

  // holder_ is only ever left unset by Runtime() = default, used solely as
  // a placeholder member (see the test fixtures under test/runtime/) that
  // gets overwritten by assignment from a properly constructed Runtime
  // before this is ever called.
  // NOLINTNEXTLINE(bugprone-exception-escape)
  const SecretHolder<secret_length>& holder() const noexcept {
    // NOLINTNEXTLINE(bugprone-unchecked-optional-access)
    return holder_.value();
  }

  // The raw pointer generate_bootstrap_key()/generate_key_switch_key()
  // want as their other Runtime's secret -- holder() stays the source of
  // truth (also needed whole by the copy-secret constructor above), this
  // just skips the intermediate SecretHolder a caller only wants the
  // pointer out of.
  const UInt::raw_value_type* secret() const noexcept { return holder().get(); }

 private:
  // cryptor_ carries the same never-unset-when-called invariant as holder_
  // above.
  cryptor_type& cryptor() {
    // NOLINTNEXTLINE(bugprone-unchecked-optional-access)
    return cryptor_.value();
  }

  std::optional<SecretHolder<secret_length>> holder_;
  std::optional<cryptor_type> cryptor_;
};

#endif