// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_TRANSPORT_HPP
#define TORQUS_TRANSPORT_HPP

#include <cstddef>
#include <vector>

#include "torqus/serialize.hpp"

namespace torqus {

// A Transport decides what shape a value takes crossing a hand-off
// boundary between roles in a protocol built on top of this library, and
// how to cross it. Every hand-off point is written once, generic over
// Transport, switched by template parameter alone:
//
//   - DirectTransport: the value itself, passed through untouched -- same
//     cost as passing the live C++ object directly, no encode/decode.
//   - SerializedTransport (the default): serialize::to_bytes'd/from_bytes'd
//     (torqus/serialize.hpp) -- the shape the same hand-off would need to
//     take crossing a real network, for a protocol whose roles are meant
//     to be splittable across machines. Raw format, interoperable with
//     other libraries; a mismatch is caught only if it changes the length.
//   - EnvelopedTransport: the same, wrapped in serialize's envelope
//     (serialize/envelope.hpp), so receive<T> rejects bytes sent as any
//     other type. For hand-offs where both ends are torqus.
struct DirectTransport {
  template <typename T>
  using wire_type = T;

  template <typename T>
  static T send(T value) {
    return value;
  }

  template <typename T>
  static T receive(T value) {
    return value;
  }
};

// Bytes in the given serialize format (serialize/format.hpp).
template <typename Format>
struct BytesTransport {
  template <typename T>
  using wire_type = std::vector<std::byte>;

  template <typename T>
  static std::vector<std::byte> send(const T& value) {
    return Format::to_bytes(value);
  }

  template <typename T>
  static T receive(const std::vector<std::byte>& bytes) {
    return Format::template from_bytes<T>(bytes);
  }
};

using SerializedTransport = BytesTransport<serialize::Raw>;
using EnvelopedTransport = BytesTransport<serialize::Enveloped>;

}  // namespace torqus

#endif  // TORQUS_TRANSPORT_HPP
