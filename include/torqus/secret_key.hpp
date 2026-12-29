// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_SECRET_KEY_HPP
#define TORQUS_SECRET_KEY_HPP

#include <cstdint>
#include <random>
#include <utility>

#include "torqus/primitive/uint.hpp"

#include "torqus/concept/tfhe.hpp"
#include "torqus/utility/secret_holder.hpp"

namespace torqus {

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
// else: Encryptor (torqus/encryptor.hpp) encrypts under it, Decryptor
// (torqus/decryptor.hpp) decrypts under it, and the functions in
// torqus/key_generation.hpp build the keys that need it. Its holder wipes the
// secret once the last copy is gone.
template <typename Params>
class SecretKey {
 public:
  using params_type = Params;
  static constexpr uint32_t secret_length = secret_size<Params>::value;

  template <typename Engine>
    requires std::uniform_random_bit_generator<Engine>
  explicit SecretKey(Engine& eng) : holder_(eng) {}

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

  const SecretHolder<secret_length>& holder() const noexcept { return holder_; }

  const UInt::raw_value_type* secret() const noexcept { return holder().get(); }

 private:
  SecretHolder<secret_length> holder_;
};

}  // namespace torqus

#endif  // TORQUS_SECRET_KEY_HPP
