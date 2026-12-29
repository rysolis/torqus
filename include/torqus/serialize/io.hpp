// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_SERIALIZE_IO_HPP
#define TORQUS_SERIALIZE_IO_HPP

#include <concepts>
#include <cstddef>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

#include "torqus/serialize/buffer.hpp"
#include "torqus/serialize/error.hpp"
#include "torqus/serialize/serde.hpp"

namespace torqus::serialize {

// A type whose encoding has a fixed length determined by T alone, which
// its Serde<T> reports as byte_size(). Every ciphertext and key type is
// one; a std::vector (vector.hpp) is not, since its length depends on its
// element count.
template <typename T>
concept fixed_size_serializable = requires {
  { Serde<T>::byte_size() } -> std::convertible_to<std::size_t>;
};

// A mismatch in N/l/n/t/m/PkSamples or coefficient width changes this
// length; a mix-up that keeps the same length (e.g. ModTorus<16, uint32_t>
// vs ModTorus<32, uint32_t>) does not -- use write_enveloped/read_enveloped
// (envelope.hpp) when that has to be caught.
template <fixed_size_serializable T>
constexpr std::size_t serialized_size() {
  return Serde<T>::byte_size();
}

// write/read actually write/read a destination (a Writer/Reader already
// in hand, or a std::ostream/std::istream -- a real file, so a huge key
// never needs a second, fully-materialized copy of itself as a byte
// buffer just to reach disk).
template <typename T>
void write(Writer& w, const T& value) {
  Serde<T>::serialize(w, value);
}

template <typename T>
T read(Reader& r) {
  return Serde<T>::deserialize(r);
}

template <typename T>
void write(std::ostream& os, const T& value) {
  Writer w(os);
  Serde<T>::serialize(w, value);
}

template <typename T>
T read(std::istream& is) {
  Reader r(is);
  return Serde<T>::deserialize(r);
}

namespace detail {

// The two ends of "an in-memory std::ostringstream/istringstream, as a
// std::vector<std::byte>" that to_bytes/from_bytes each need one
// direction of -- pulled out so neither buries that conversion inside
// its own actual job (driving Serde<T> against a stream).

inline std::vector<std::byte> extract_bytes(std::ostringstream&& oss) {
  std::string s = std::move(oss).str();
  const auto* begin = reinterpret_cast<const std::byte*>(s.data());
  return std::vector<std::byte>(begin, begin + s.size());
}

inline std::istringstream as_istringstream(
    const std::vector<std::byte>& bytes) {
  return std::istringstream(
      std::string(reinterpret_cast<const char*>(bytes.data()), bytes.size()),
      std::ios::binary);
}

}  // namespace detail

// to_bytes/from_bytes don't write/read anywhere -- no destination, just a
// value in and a value (a std::vector<std::byte>) back out, via an
// in-memory std::ostringstream/istringstream under the hood. The one-shot
// convenience for the shape a REST call would actually send/receive --
// one extra in-memory copy (string <-> vector<byte>), fine for that size
// of value, not the huge-key path write/read above are for.
template <typename T>
std::vector<std::byte> to_bytes(const T& value) {
  std::ostringstream oss(std::ios::binary);
  Writer w(oss);
  Serde<T>::serialize(w, value);
  return detail::extract_bytes(std::move(oss));
}

// Rejects, with format_error, input that isn't exactly one encoding of T:
// decoding must neither run out of bytes nor leave any over. For a
// fixed_size_serializable T the length is also checked up front, so a
// wrong-sized buffer fails before any decoding. The stream read<T> above
// checks neither, since more data may legitimately follow.
template <typename T>
T from_bytes(const std::vector<std::byte>& bytes) {
  if constexpr (fixed_size_serializable<T>) {
    if (bytes.size() != serialized_size<T>()) {
      throw format_error("serialize::from_bytes: expected " +
                         std::to_string(serialized_size<T>()) + " bytes, got " +
                         std::to_string(bytes.size()));
    }
  }
  std::istringstream iss = detail::as_istringstream(bytes);
  Reader r(iss);
  T value = [&] {
    try {
      return Serde<T>::deserialize(r);
    } catch (const std::out_of_range&) {
      throw format_error(
          "serialize::from_bytes: input ends in the middle of the encoded "
          "value");
    }
  }();
  if (iss.peek() != std::istringstream::traits_type::eof()) {
    throw format_error(
        "serialize::from_bytes: " +
        std::to_string(bytes.size() - static_cast<std::size_t>(iss.tellg())) +
        " trailing bytes after the encoded value");
  }
  return value;
}

}  // namespace torqus::serialize

#endif  // TORQUS_SERIALIZE_IO_HPP
