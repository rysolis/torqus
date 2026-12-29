// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_STRUCTURE_CIPHERTEXT_TRGSW_HPP
#define TORQUS_STRUCTURE_CIPHERTEXT_TRGSW_HPP

#include <array>
#include <bit>
#include <concepts>
#include <cstddef>
#include <cstdint>
#include <iostream>

#include "torqus/primitive/concept/primitive.hpp"
#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly.hpp"
#include "torqus/algebra/poly_mul.hpp"
#include "torqus/algebra/vector.hpp"

#include "torqus/concept/tfhe.hpp"
#include "torqus/structure/ciphertext/trgsw.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"
#include "torqus/structure/gadget/gadget_matrix.hpp"

namespace torqus {

// PolyMul is the polynomial multiplication the external product multiplies
// this TRGSW with (see torqus/algebra/poly_mul.hpp). The rows hold Poly<Torus,
// N> here; for a PolyMul that transforms polynomials, the specialization below
// holds them transformed. A TRGSW as encrypted is for SchoolbookPolyMul;
// bootstrap_key::prepare makes a bootstrap key's TRGSWs for another one.
template <torus_concept Torus, uint32_t N, uint32_t l,
          typename PolyMul = SchoolbookPolyMul>
class TRGSW {
 public:
  TRGSW() = default;
  TRLWE<Torus, N>& operator[](size_t idx) noexcept { return trlwe_rows_[idx]; }
  const TRLWE<Torus, N>& operator[](size_t idx) const noexcept {
    return trlwe_rows_[idx];
  }

  // Row-wise TRLWE +=: TRGSW(0) is closed under this (each row stays a
  // TRLWE(0)), which is what lets trgsw::public_encrypt sum a random
  // subset of PublicKey's TRGSW(0) samples the same way PublicKey::encrypt
  // already does for TLWE/TRLWE.
  TRGSW& operator+=(const TRGSW& other) {
    for (size_t i = 0; i < trlwe_rows_.size(); ++i) {
      trlwe_rows_[i] += other.trlwe_rows_[i];
    }
    return *this;
  }

  uint32_t level() const noexcept { return 2 * l; }

  friend std::ostream& operator<<(std::ostream& os, const TRGSW& trgsw) {
    os << "TRGSW\n";
    for (size_t i = 0; i < trgsw.level(); ++i) {
      os << trgsw.trlwe_rows_[i] << "\n";
    }
    os << "\n";
    return os;
  }

 private:
  // TRLWE isn't a numeric primitive Vector<T,Size> is built for (no
  // raw_value_type/proxy storage), but it's already heap-indirected via
  // its own Poly/Vector members, so it's cheap to move regardless of how
  // this outer container stores it. 2*l is small (l is a decomposition
  // length, ~6-7) and fixed at compile time, so std::array inlines it
  // with no extra allocation -- see BootstrapKey's own storage comment
  // for the contrasting case (n can be large).
  std::array<TRLWE<Torus, N>, std::size_t{2} * l> trlwe_rows_;
};

// A TRGSW whose row polynomials are held as PolyMul::forward made them, so
// the external product multiplies with them as they are.
template <torus_concept Torus, uint32_t N, uint32_t l, typename PolyMul>
  requires poly_mul_traits<PolyMul>::template
transforms<Poly<Torus, N>> class TRGSW<Torus, N, l, PolyMul> {
  using RowPoly =
      typename poly_mul_traits<PolyMul>::template transformed_type<Torus, N>;

 public:
  class Row {
   public:
    RowPoly& a() noexcept { return a_; }
    const RowPoly& a() const noexcept { return a_; }
    RowPoly& b() noexcept { return b_; }
    const RowPoly& b() const noexcept { return b_; }

   private:
    RowPoly a_{};
    RowPoly b_{};
  };

  TRGSW() = default;
  Row& operator[](size_t idx) noexcept { return rows_[idx]; }
  const Row& operator[](size_t idx) const noexcept { return rows_[idx]; }

  uint32_t level() const noexcept { return 2 * l; }

 private:
  std::array<Row, std::size_t{2} * l> rows_{};
};

template <typename To, typename From, uint32_t N, uint32_t l>
  requires explicitly_convertible_to_concept<From, To>
inline TRGSW<To, N, l> convert_to(const TRGSW<From, N, l>& src) {
  TRGSW<To, N, l> dst(static_cast<uint32_t>(src[0].a().size()),
                      src.level() >> 1);
  for (size_t i = 0; i < src.level(); ++i) {
    dst[i] = convert_to<To>(src[i]);
  }
  return dst;
}

// ct += mu * gadget::matrix<B>: mu / B^(j + 1) on the torus is added to row
// j's a()[0] and to row l + j's b()[0], which makes a TRGSW of 0 one of mu.
template <torus_concept Torus, uint32_t N, uint32_t l, uint32_t B,
          std::unsigned_integral Word>
TRGSW<Torus, N, l>& operator+=(TRGSW<Torus, N, l>& ct,
                               const gadget::Multiple<B, Word>& g) {
  constexpr uint32_t Bbit = std::bit_width(B - 1);
  static_assert(Torus::qbit >= Bbit * l,
                "Torus qbit must be greater than or equal to Bbit * l");

  for (size_t j = 0; j < l; ++j) {
    const Torus m = uint_for_t<Torus>(g.mu) * gadget::entry<Torus, B>(j);
    ct[j].a()[0] = static_cast<Torus>(ct[j].a()[0]) + m;
    ct[l + j].b()[0] = static_cast<Torus>(ct[l + j].b()[0]) + m;
  }
  return ct;
}

}  // namespace torqus

#endif  // TORQUS_STRUCTURE_CIPHERTEXT_TRGSW_HPP