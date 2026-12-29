// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_ALGEBRA_ROTATE_HPP
#define TORQUS_ALGEBRA_ROTATE_HPP

#include <cstddef>
#include <cstdint>

#include "torqus/algebra/detail/coeff_expr.hpp"
#include "torqus/algebra/poly.hpp"

namespace torqus {

// X^m * p mod (X^N + 1), computed coefficient by coefficient when read.
template <typename T, uint32_t N>
class RotateExpr : public coeff_expr_tag {
 public:
  using value_type = T;
  static constexpr uint32_t size() { return N; }

  RotateExpr(const Poly<T, N>& p, uint32_t m) : p_(p), m_(m % (2 * N)) {}

  T operator[](size_t i) const {
    const size_t j = (i + (std::size_t{2} * N) - m_) % N;
    const bool neg = (((j + m_) / N) & 1U) != 0;
    return neg ? -p_[j] : p_[j];
  }

  bool reads(const void* addr) const {
    return static_cast<const void*>(&p_) == addr;
  }

 private:
  const Poly<T, N>& p_;
  uint32_t m_;
};

// Refers to p: assign or add it to a Poly while p is alive.
template <typename T, uint32_t N>
[[nodiscard]] RotateExpr<T, N> rotate(const Poly<T, N>& p, uint32_t m) {
  return {p, m};
}

}  // namespace torqus

#endif  // TORQUS_ALGEBRA_ROTATE_HPP
