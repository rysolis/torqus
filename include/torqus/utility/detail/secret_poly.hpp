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
// can't be copied or moved, and its Poly base is private: the secret is read
// only by add_product_to and sub_product_from, which add its product with a
// Poly into another Poly without copying it. What they leave in out is the
// caller's to protect.
template <typename T, uint32_t Size>
class SecretPoly : private Poly<T, Size> {
 public:
  using Poly<T, Size>::Poly;

  SecretPoly(const SecretPoly&) = delete;
  SecretPoly& operator=(const SecretPoly&) = delete;

  ~SecretPoly() { wipe(this->data(), Size); }

  // out += s * rhs and out -= s * rhs, s the secret held.
  template <typename Torus>
  void add_product_to(Poly<Torus, Size>& out,
                      const Poly<Torus, Size>& rhs) const {
    out += SchoolbookPolyMul::multiply(base(), rhs);
  }
  template <typename Torus>
  void sub_product_from(Poly<Torus, Size>& out,
                        const Poly<Torus, Size>& rhs) const {
    out -= SchoolbookPolyMul::multiply(base(), rhs);
  }

 private:
  const Poly<T, Size>& base() const noexcept { return *this; }
};

}  // namespace torqus::detail

#endif  // TORQUS_UTILITY_DETAIL_SECRET_POLY_HPP
