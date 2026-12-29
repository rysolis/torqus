// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_STRUCTURE_CIPHERTEXT_TRLWE_HPP
#define TORQUS_STRUCTURE_CIPHERTEXT_TRLWE_HPP

#include <concepts>

#include "torqus/primitive/concept/convertible.hpp"
#include "torqus/primitive/concept/primitive.hpp"
#include "torqus/primitive/concept/torus.hpp"
#include "torqus/primitive/modint.hpp"
#include "torqus/primitive/torus.hpp"

#include "torqus/algebra/poly.hpp"
#include "torqus/algebra/rotate.hpp"

namespace torqus {

// A TRLWE-shaped pair of coefficient expressions (see
// torqus/algebra/detail/coeff_expr.hpp), computed when a TRLWE is made from it.
template <typename A, typename B>
class TrlweExpr {
 public:
  TrlweExpr(A a, B b) : a_(a), b_(b) {}

  const A& a() const noexcept { return a_; }
  const B& b() const noexcept { return b_; }

 private:
  A a_;
  B b_;
};

template <torus_concept Torus, uint32_t N>
class TRLWE;

// X^m * trlwe, both polynomials rotated. Refers to trlwe.
template <torus_concept Torus, uint32_t N>
[[nodiscard]] auto rotate(const TRLWE<Torus, N>& trlwe, uint32_t m) {
  return TrlweExpr(rotate(trlwe.a(), m), rotate(trlwe.b(), m));
}

template <typename A, typename B, torus_concept Torus, uint32_t N>
[[nodiscard]] auto operator-(const TrlweExpr<A, B>& lhs,
                             const TRLWE<Torus, N>& rhs) {
  return TrlweExpr(lhs.a() - rhs.a(), lhs.b() - rhs.b());
}

template <torus_concept Torus, uint32_t N>
class TRLWE {
 public:
  TRLWE() = default;
  // NOLINT(bugprone-easily-swappable-parameters)
  TRLWE(const Poly<Torus, N>& a, const Poly<Torus, N>& b) : a_(a), b_(b) {}

  template <typename A, typename B>
  TRLWE(const TrlweExpr<A, B>& expr) : a_(expr.a()), b_(expr.b()) {}

  template <typename F>
    requires requires(F& f) {
      { std::invoke(f) } -> explicitly_convertible_to_concept<Torus>;
    }
  TRLWE(F&& f) : a_(std::forward<F>(f)) {}

  Poly<Torus, N>& a() { return a_; }
  const Poly<Torus, N>& a() const { return a_; }
  Poly<Torus, N>& b() { return b_; }
  const Poly<Torus, N>& b() const { return b_; }

  TRLWE& operator+=(const TRLWE& other) {
    a_ += other.a_;
    b_ += other.b_;
    return *this;
  }

  // |e1 - e2| <= |e1| + |e2|
  TRLWE& operator-=(const TRLWE& other) {
    a_ -= other.a_;
    b_ -= other.b_;
    return *this;
  }

  friend std::ostream& operator<<(std::ostream& os, const TRLWE& trlwe) {
    os << "TRLWE(a: " << trlwe.a_ << ", b: " << trlwe.b_ << ")";
    return os;
  }

 private:
  Poly<Torus, N> a_;
  Poly<Torus, N> b_;
};

template <typename To, typename From, uint32_t N>
  requires explicitly_convertible_to_concept<To, From>
inline TRLWE<To, N> convert_to(TRLWE<From, N>&& src) {
  return TRLWE<To, N>(convert_to<To, N>(std::move(src.a())),
                      convert_to<To, N>(std::move(src.b())));
}

template <typename To, typename From, uint32_t N>
  requires explicitly_convertible_to_concept<To, From>
inline TRLWE<To, N> convert_to(const TRLWE<From, N>& src) {
  return TRLWE<To, N>(convert_to<To, N>(src.a()), convert_to<To, N>(src.b()));
}

}  // namespace torqus

#endif  // TORQUS_STRUCTURE_CIPHERTEXT_TRLWE_HPP