// Copyright 2027 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_UTILITY_DETAIL_SECRET_POLY_HPP
#define TORQUS_UTILITY_DETAIL_SECRET_POLY_HPP

#include <cstdint>

#include "torqus/algebra/poly.hpp"
#include "torqus/algebra/poly_mul.hpp"

#include "torqus/utility/detail/secret_buffer.hpp"

namespace torqus::detail {

// A Poly holding a copy of a secret, wiped before its memory is freed. It
// can't be copied or moved, and its Poly base is private: it is read through
// s * rhs, SchoolbookPolyMul's expression for its Poly and rhs, which refers
// to the secret and is accumulated into a Poly with += or -= without copying
// it. What that leaves in the Poly is the caller's to protect.
template <typename T, uint32_t Size>
class SecretPoly : private Poly<T, Size> {
 public:
  using Poly<T, Size>::Poly;

  SecretPoly(const SecretPoly&) = delete;
  SecretPoly& operator=(const SecretPoly&) = delete;

  ~SecretPoly() { wipe(this->data(), Size); }

  template <typename Torus>
  [[nodiscard]] auto operator*(const Poly<Torus, Size>& rhs) const {
    return SchoolbookPolyMul::multiply(static_cast<const Poly<T, Size>&>(*this),
                                       rhs);
  }
};

}  // namespace torqus::detail

#endif  // TORQUS_UTILITY_DETAIL_SECRET_POLY_HPP
