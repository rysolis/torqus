// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_SERIALIZE_ERROR_HPP
#define TORQUS_SERIALIZE_ERROR_HPP

#include <stdexcept>

namespace torqus::serialize {

// Input that is not exactly one encoding of what the caller asked for: wrong
// length, a stream or buffer that ends in the middle of the value, trailing
// bytes, wrong envelope magic/version/descriptor, a ModInt<P> value at or
// above P, or an out-of-range secret element. Every serialize read reports
// bad input this way only.
class format_error : public std::runtime_error {
 public:
  using std::runtime_error::runtime_error;
};

}  // namespace torqus::serialize

#endif  // TORQUS_SERIALIZE_ERROR_HPP
