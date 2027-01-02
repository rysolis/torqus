// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_SECRET_KEY_HPP
#define TORQUS_SECRET_KEY_HPP

#include <cstdint>
#include <random>
#include <utility>

#include "torqus/concept/tfhe.hpp"
#include "torqus/utility/detail/secret_buffer.hpp"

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
// (torqus/decryptor.hpp) decrypts under it, the functions in
// torqus/key_generation.hpp build the keys that need it, and
// serialize::write_secret / read_secret (torqus/serialize/secret.hpp) save
// and load it. A key, its copies, the keys from as(), and the Encryptors and
// Decryptors made from any of them share one secret, which is wiped once the
// last of them is gone.
template <typename Params>
class SecretKey {
 public:
  using params_type = Params;
  static constexpr uint32_t secret_length = secret_size<Params>::value;

  template <typename Engine>
    requires std::uniform_random_bit_generator<Engine>
  explicit SecretKey(Engine& eng) : buffer_(eng) {}

  // The same secret, read as another Params of the same length (e.g. an
  // Rlwe secret's coefficients as the Lwe secret of a sample-extracted
  // ciphertext). The two keys share the secret.
  template <typename OtherParams>
    requires(secret_size<OtherParams>::value == secret_length)
  SecretKey<OtherParams> as() const {
    return SecretKey<OtherParams>(buffer_);
  }

  // The buffer behind the key, for torqus's own use (Encryptor, Decryptor,
  // key generation, serialize::read_secret / write_secret, as()). Its type is
  // in detail: not for applications, and not covered by API stability.
  explicit SecretKey(detail::SecretBuffer<secret_length> buffer)
      : buffer_(std::move(buffer)) {}

  const detail::SecretBuffer<secret_length>& buffer() const noexcept {
    return buffer_;
  }

 private:
  detail::SecretBuffer<secret_length> buffer_;
};

}  // namespace torqus

#endif  // TORQUS_SECRET_KEY_HPP
