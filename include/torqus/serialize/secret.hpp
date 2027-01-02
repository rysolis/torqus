// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_SERIALIZE_SECRET_HPP
#define TORQUS_SERIALIZE_SECRET_HPP

#include <concepts>
#include <cstddef>
#include <cstdint>
#include <istream>
#include <ostream>
#include <span>
#include <stdexcept>
#include <string>

#include "torqus/primitive/uint.hpp"

#include "torqus/secret_key.hpp"
#include "torqus/serialize/buffer.hpp"
#include "torqus/serialize/error.hpp"

namespace torqus::serialize {

// A secret key's encoding: each element (0 or 1) as a little-endian u32,
// in order. Unencrypted, as other FHE libraries save secret keys;
// encrypting it at rest is the application's job.
//
// These are named functions rather than a Serde<SecretKey>, so a secret can
// never go out through to_bytes or a Transport by accident.
//
// To encrypt without leaving plaintext behind, use the span overloads
// with a locked, zeroed-on-free buffer (e.g. sodium_malloc), or the
// stream overloads with an encrypting std::streambuf. Going through
// std::ostringstream leaves unzeroed copies of the plaintext in freed
// heap memory.
//
//   serialize::write_secret(os, secret_key);
//   auto key = serialize::read_secret<SecretKey<Lwe>>(is);

namespace detail {

template <typename Key>
concept secret_key_concept =
    std::same_as<Key, SecretKey<typename Key::params_type>>;

inline uint32_t checked_secret_bit(uint32_t v) {
  if (v > 1) {
    throw format_error("serialize::read_secret: element is " +
                       std::to_string(v) + ", not 0 or 1");
  }
  return v;
}

}  // namespace detail

// The number of bytes write_secret writes for a Key.
template <detail::secret_key_concept Key>
constexpr std::size_t serialized_secret_size() {
  return std::size_t{Key::secret_length} * sizeof(uint32_t);
}

template <typename Params>
void write_secret(std::ostream& os, const SecretKey<Params>& key) {
  const auto* secret = key.buffer().shared().get();
  Writer w(os);
  for (uint32_t i = 0; i < SecretKey<Params>::secret_length; ++i) {
    w.write(static_cast<uint32_t>(secret[i]));
  }
}

template <detail::secret_key_concept Key>
Key read_secret(std::istream& is) {
  using Raw = UInt::raw_value_type;
  Reader r(is);
  return Key(torqus::detail::SecretBuffer<Key::secret_length>(
      torqus::detail::secret_fill, [&] {
        uint32_t v;
        r.read(v);
        return static_cast<Raw>(detail::checked_secret_bit(v));
      }));
}

// out must be exactly serialized_secret_size<SecretKey<Params>>() bytes.
template <typename Params>
void write_secret(std::span<std::byte> out, const SecretKey<Params>& key) {
  using Key = SecretKey<Params>;
  if (out.size() != serialized_secret_size<Key>()) {
    throw std::invalid_argument(
        "serialize::write_secret: buffer is " + std::to_string(out.size()) +
        " bytes, expected " + std::to_string(serialized_secret_size<Key>()));
  }
  const auto* secret = key.buffer().shared().get();
  for (uint32_t i = 0; i < Key::secret_length; ++i) {
    const auto v = static_cast<uint32_t>(secret[i]);
    for (std::size_t k = 0; k < sizeof(uint32_t); ++k) {
      out[i * sizeof(uint32_t) + k] = static_cast<std::byte>(v >> (8 * k));
    }
  }
}

// Rejects input whose length isn't exactly serialized_secret_size<Key>().
template <detail::secret_key_concept Key>
Key read_secret(std::span<const std::byte> in) {
  using Raw = UInt::raw_value_type;
  if (in.size() != serialized_secret_size<Key>()) {
    throw format_error("serialize::read_secret: expected " +
                       std::to_string(serialized_secret_size<Key>()) +
                       " bytes, got " + std::to_string(in.size()));
  }
  std::size_t pos = 0;
  return Key(torqus::detail::SecretBuffer<Key::secret_length>(
      torqus::detail::secret_fill, [&] {
        uint32_t v = 0;
        for (std::size_t k = 0; k < sizeof(uint32_t); ++k) {
          v |= static_cast<uint32_t>(in[pos++]) << (8 * k);
        }
        return static_cast<Raw>(detail::checked_secret_bit(v));
      }));
}

}  // namespace torqus::serialize

#endif  // TORQUS_SERIALIZE_SECRET_HPP
