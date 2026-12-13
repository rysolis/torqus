// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_SERIALIZE_VECTOR_HPP
#define TFHE_SERIALIZE_VECTOR_HPP

#include <cstdint>
#include <vector>

#include "tfhe/serialize/buffer.hpp"
#include "tfhe/serialize/serde.hpp"

namespace serialize {

// A std::vector of any serializable T: the element count as a uint64_t
// (little-endian), then each element's own encoding -- the same layout as
// serde/bincode's encoding of a Rust Vec<T> (as TFHE-rs uses). Its length
// depends on the count, so there is no byte_size(); from_bytes still
// rejects trailing or missing bytes, and the envelope does not apply.
template <typename T>
struct Serde<std::vector<T>> {
  static void serialize(Writer& w, const std::vector<T>& values) {
    w.write(static_cast<uint64_t>(values.size()));
    for (const T& v : values) {
      Serde<T>::serialize(w, v);
    }
  }

  // The count comes from untrusted input, so capacity grows only as
  // elements actually decode; a corrupt count runs out of input and throws
  // instead of allocating for it.
  static std::vector<T> deserialize(Reader& r) {
    uint64_t count;
    r.read(count);
    std::vector<T> values;
    for (uint64_t i = 0; i < count; ++i) {
      // NOLINTNEXTLINE(performance-inefficient-vector-operation)
      values.push_back(Serde<T>::deserialize(r));
    }
    return values;
  }
};

}  // namespace serialize

#endif  // TFHE_SERIALIZE_VECTOR_HPP
