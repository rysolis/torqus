// Copyright 2027 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_UTILITY_DETAIL_SECRET_POLY_HPP
#define TORQUS_UTILITY_DETAIL_SECRET_POLY_HPP

#include <cstdint>

#include "torqus/algebra/poly.hpp"

#include "torqus/utility/detail/secret_buffer.hpp"

namespace torqus::detail {

// A Poly holding a copy of a secret, wiped before its memory is freed. It
// can't be copied or moved, and its Poly base is private, so its buffer
// can't be reassigned or swapped out through a Poly&. poly() reads it as a
// const Poly; a Poly copied from that is not wiped.
template <typename T, uint32_t Size>
class SecretPoly : private Poly<T, Size> {
 public:
  using Poly<T, Size>::Poly;

  SecretPoly(const SecretPoly&) = delete;
  SecretPoly& operator=(const SecretPoly&) = delete;

  ~SecretPoly() { wipe(this->data(), Size); }

  const Poly<T, Size>& poly() const noexcept { return *this; }
};

}  // namespace torqus::detail

#endif  // TORQUS_UTILITY_DETAIL_SECRET_POLY_HPP
