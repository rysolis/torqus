// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_SECRET_KEY_HPP
#define TFHE_SECRET_KEY_HPP

#include <cstdint>
#include <optional>
#include <random>
#include <utility>

#include "primitive/uint.hpp"

#include "tfhe/concept/tfhe.hpp"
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

// SecretKey is one secret key for Params (Lwe- or Rlwe-shaped), and nothing
// else: Encryptor (tfhe/encryptor.hpp) encrypts under it, Decryptor
// (tfhe/decryptor.hpp) decrypts under it, and the functions in
// tfhe/key_generation.hpp build the keys that need it. Its holder wipes the
// secret once the last copy is gone.
template <typename Params>
class SecretKey {
 public:
  using params_type = Params;
  static constexpr uint32_t secret_length = secret_size<Params>::value;

  SecretKey() = default;

  template <typename Engine>
    requires std::uniform_random_bit_generator<Engine>
  explicit SecretKey(Engine& eng) : holder_(std::in_place, eng) {}

  // From a saved secret (see serialize/secret.hpp).
  explicit SecretKey(SecretHolder<secret_length> holder)
      : holder_(std::move(holder)) {}

  // The same secret, read as another Params of the same length (e.g. an
  // Rlwe secret's coefficients as the Lwe secret of a sample-extracted
  // ciphertext).
  template <typename OtherParams>
    requires(secret_size<OtherParams>::value == secret_length)
  explicit SecretKey(const SecretKey<OtherParams>& other)
      : holder_(other.holder()) {}

  // holder_ is only ever left unset by SecretKey() = default, used solely as
  // a placeholder member that gets overwritten by assignment from a properly
  // constructed SecretKey before this is ever called.
  // NOLINTNEXTLINE(bugprone-exception-escape)
  const SecretHolder<secret_length>& holder() const noexcept {
    // NOLINTNEXTLINE(bugprone-unchecked-optional-access)
    return holder_.value();
  }

  const UInt::raw_value_type* secret() const noexcept { return holder().get(); }

 private:
  std::optional<SecretHolder<secret_length>> holder_;
};

#endif  // TFHE_SECRET_KEY_HPP
