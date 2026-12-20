// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_BOOTSTRAP_KEY_HPP
#define TFHE_BOOTSTRAP_KEY_HPP

#include <concepts>
#include <cstddef>
#include <cstdint>
#include <vector>

#include "algebra/poly.hpp"
#include "algebra/poly_mul.hpp"

#include "tfhe/structure/ciphertext/trgsw.hpp"
#include "tfhe/utility/analysis/tracker_if.hpp"

// PolyMul is the polynomial multiplication the key's TRGSWs are for (see
// TRGSW). The key as generated is for SchoolbookPolyMul;
// bootstrap_key::prepare makes it for another one.
template <torus_concept Torus, uint32_t N_, uint32_t l_, uint32_t n_,
          typename PolyMul = SchoolbookPolyMul>
class BootstrapKey {
 public:
  static constexpr uint32_t N = N_;
  static constexpr uint32_t l = l_;
  static constexpr uint32_t n = n_;

  BootstrapKey() = default;
  TRGSW<Torus, N, l, PolyMul>& operator[](size_t idx) noexcept {
    return bks_[idx];
  }
  const TRGSW<Torus, N, l, PolyMul>& operator[](size_t idx) const noexcept {
    return bks_[idx];
  }

  const void* identity() const noexcept { return bks_[0].identity(); }

 private:
  // n is fixed at compile time but, unlike TRGSW's own 2*l rows (see
  // trgsw.hpp), can be large in practice (e.g. 630) -- inlining n TRGSWs
  // the way TRGSW inlines its rows would make BootstrapKey itself large
  // to construct/copy, so this stays a single heap-indirected buffer
  // instead.
  std::vector<TRGSW<Torus, N, l, PolyMul>> bks_ =
      std::vector<TRGSW<Torus, N, l, PolyMul>>(n);
};

namespace bootstrap_key {

template <typename Lwe, typename Rlwe, typename Decomp, typename Cryptor>
  requires tlwe_concept<Lwe> && trlwe_concept<Rlwe> && decompose_concept<Decomp>
BootstrapKey<typename Rlwe::torus_type, Rlwe::N, Decomp::l,
             Lwe::n> static generate(Cryptor& cryptor,
                                     const UInt::raw_value_type* secret) {
  using rTorus = Rlwe::torus_type;
  using rWord = typename rTorus::raw_value_type;
  static constexpr uint32_t N = Rlwe::N;
  static constexpr uint32_t B = Decomp::B;
  static constexpr uint32_t Bbit = std::bit_width(B - 1);
  static constexpr uint32_t l = Decomp::l;
  static constexpr uint32_t n = Lwe::n;

  BootstrapKey<rTorus, N, l, n> bk;
  for (size_t i = 0; i < n; ++i) {
    for (size_t j = 0; j < l; ++j) {
      bk[i][j] = cryptor.encrypt(Poly<rTorus, N>());
      bk[i][l + j] = cryptor.encrypt(Poly<rTorus, N>());

      rTorus v(static_cast<rWord>(secret[i]), rWord{1} << (Bbit * (j + 1)));

      bk[i][j].a()[0] = static_cast<rTorus>(bk[i][j].a()[0]) + v;
      bk[i][l + j].b()[0] = static_cast<rTorus>(bk[i][l + j].b()[0]) + v;
    }
  }

  return bk;
}

// The key for PolyMul, made once from the key as generated or
// deserialized: a reference to bk itself for SchoolbookPolyMul, and
// otherwise a key whose row polynomials PolyMul::forward has transformed
// (or copied as they are, for a PolyMul that does not transform). Gates and
// circuits run with the multiplication the key they are given is for.
//
// The noise trackers know the key as generated, so a key prepared for
// another PolyMul is not tracked.
template <typename PolyMul, torus_concept Torus, uint32_t N, uint32_t l,
          uint32_t n>
decltype(auto) prepare(const BootstrapKey<Torus, N, l, n>& bk) {
  if constexpr (std::same_as<PolyMul, SchoolbookPolyMul>) {
    return (bk);
  } else {
    using traits = poly_mul_traits<PolyMul>;
    BootstrapKey<Torus, N, l, n, PolyMul> prepared;
    for (size_t i = 0; i < n; ++i) {
      for (size_t j = 0; j < std::size_t{2} * l; ++j) {
        if constexpr (traits::template transforms<Poly<Torus, N>>) {
          prepared[i][j].a() = traits::forward(bk[i][j].a());
          prepared[i][j].b() = traits::forward(bk[i][j].b());
        } else {
          prepared[i][j] = bk[i][j];
        }
      }
    }
    return prepared;
  }
}

}  // namespace bootstrap_key

#endif  // TFHE_BOOTSTRAP_KEY_HPP