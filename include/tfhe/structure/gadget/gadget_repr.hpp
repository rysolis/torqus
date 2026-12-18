// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_GADGET_REPR_HPP
#define TFHE_GADGET_REPR_HPP

#include <bit>
#include <bitset>
#include <concepts>
#include <cstdint>
#include <iostream>
#include <vector>

#include "primitive/concept/torus.hpp"
#include "primitive/torus.hpp"
#include "primitive/uint.hpp"

#include "algebra/poly.hpp"

#include "tfhe/concept/tfhe.hpp"
#include "tfhe/structure/ciphertext/trlwe.hpp"

namespace {

// The functions below all do their shifting in TorusWord (Torus's own
// raw_value_type), not UInt::raw_value_type: once Torus is wider than
// UInt (see primitive/word.hpp), a shift amount can exceed UInt's own bit
// width, so the bits being shifted have to still be there. Only the
// final result -- always < Params::B, a small decomposition digit --
// narrows down to UInt.

namespace classical {

template <decompose_concept Params, torus_concept Torus>
UInt gadget_digit(const Torus& v, size_t i) {
  using TorusWord = typename Torus::raw_value_type;
  static constexpr uint32_t Bbit = std::bit_width(Params::B - 1);
  size_t shift = Torus::qbit - (Bbit * (i + 1));
  assert(shift <= (Torus::qbit - Bbit));

  TorusWord w = static_cast<TorusWord>(v);
  UInt::raw_value_type tmp =
      static_cast<UInt::raw_value_type>((w >> shift) & (Params::B - 1));
  return UInt(tmp);
}

// B/l taken as explicit values (not a Decomp-shaped Params type) so this
// is reusable by any base/level pair, e.g. kst_params's K/t
// (key_switch.hpp's own gadget_digit above is the same algorithm under
// that naming).
template <uint32_t B, uint32_t l, torus_concept Torus, uint32_t N>
Torus reconstruct(const std::vector<Poly<UInt, N>>& repr, size_t j) {
  using TorusWord = typename Torus::raw_value_type;
  static constexpr uint32_t Bbit = std::bit_width(B - 1);

  TorusWord m = 0;
  for (size_t i = 0; i < l; ++i) {
    size_t shift = Torus::qbit - (Bbit * (i + 1));
    assert(shift <= (Torus::qbit - Bbit));
    TorusWord v =
        static_cast<TorusWord>(static_cast<UInt::raw_value_type>(repr[i][j]));
    m |= v << shift;
  }
  return Torus(m);
}

}  // namespace classical

namespace balanced {

// Compute {d_i} s.t. v = sum_i (d_i * B^i), where d_i in [-B/2, B/2).
//  v = sum_i (d_i * B^i) = sum_i (e_i - (Bg/2)) * B^i = sum_i (e_i * B^i) -
// (Bg/2) * sum_i (B^i).
// Therfore, we add an offset of (Bg/2) * sum_i (B^i) to v before decomposition.
template <decompose_concept Params, torus_concept Torus>
UInt gadget_digit(const Torus& v, size_t i) {
  using TorusWord = typename Torus::raw_value_type;
  static constexpr uint32_t Bbit = std::bit_width(Params::B - 1);
  size_t shift = Torus::qbit - (Bbit * (i + 1));
  assert(shift <= (Torus::qbit - Bbit));

  // To mitigate the effect of quantization error, we add a rounding offset
  // before extraction.
  TorusWord round = 0;
  if constexpr (Torus::qbit - (Bbit * Params::l) > 0) {
    round = TorusWord{1} << (Torus::qbit - (Bbit * Params::l) - 1);
  }
  TorusWord offset = 0;
  for (size_t j = 0; j < Params::l; ++j) {
    offset += static_cast<TorusWord>(Params::B / 2)
              << (Torus::qbit - (Bbit * (j + 1)));
  }
  TorusWord w = static_cast<TorusWord>(v) + offset + round;
  TorusWord digit = (w >> shift) & (Params::B - 1);
  UInt::raw_value_type tmp =
      static_cast<UInt::raw_value_type>(digit) - (Params::B / 2);
  return UInt(tmp);
}

template <typename Rlwe, typename Decomp, torus_concept Torus>
  requires trlwe_concept<Rlwe> && decompose_concept<Decomp>
Torus reconstruct(const std::vector<Poly<UInt, Rlwe::N>>& repr, size_t j) {
  static constexpr uint32_t l = Decomp::l;
  static constexpr uint32_t B = Decomp::B;
  static constexpr uint32_t Bbit = std::bit_width(B - 1);

  using TorusWord = typename Torus::raw_value_type;
  TorusWord offset = 0;
  for (size_t i = 0; i < l; ++i) {
    offset += static_cast<TorusWord>(B / 2) << (Torus::qbit - (Bbit * (i + 1)));
  }
  TorusWord m = 0;
  for (size_t i = 0; i < l; ++i) {
    size_t shift = Torus::qbit - (Bbit * (i + 1));
    assert(shift <= (Torus::qbit - Bbit));

    UInt::raw_value_type v = static_cast<UInt::raw_value_type>(repr[i][j]);
    TorusWord digit = static_cast<TorusWord>((v + (B / 2)) & (B - 1));
    m |= digit << shift;
  }
  m -= offset;
  return Torus(m);
}

}  // namespace balanced

}  // namespace

template <typename Rlwe, typename Decomp>
  requires trlwe_concept<Rlwe> && decompose_concept<Decomp>
class GadgetRepr {
 public:
  static constexpr uint32_t N = Rlwe::N;

  static constexpr uint32_t l = Decomp::l;
  static constexpr uint32_t B = Decomp::B;
  static constexpr uint32_t Bbit = std::bit_width(B - 1);

  // poly is a Poly<Torus, N> or a coefficient expression evaluating to one;
  // each coefficient is read once. Torus should be ModTorus<QBit>.
  template <typename P>
    requires torus_concept<typename P::value_type> && (P::size() == N)
  explicit GadgetRepr(const P& poly) {
    using Torus = typename P::value_type;
    static_assert(Torus::qbit >= Bbit * l,
                  "Torus qbit must be greater than or equal to Bbit * l");
    for (size_t j = 0; j < N; ++j) {
      const auto coeff = static_cast<Torus>(poly[j]);
      for (size_t i = 0; i < l; ++i) {
        repr_[i][j] = balanced::gadget_digit<Decomp>(coeff, i);
      }
    }
  }

  template <typename Torus>
  inline Poly<Torus, N> reconstruct() const {
    Poly<Torus, N> poly;

    for (size_t j = 0; j < N; ++j) {
      poly[j] = balanced::reconstruct<Rlwe, Decomp, Torus>(repr_, j);
    }

    return poly;
  }

  Poly<UInt, N>& operator[](size_t idx) noexcept { return repr_[idx]; }
  const Poly<UInt, N>& operator[](size_t idx) const noexcept {
    return repr_[idx];
  }

  friend std::ostream& operator<<(std::ostream& os, const GadgetRepr& repr) {
    for (size_t i = 0; i < repr.repr_.size(); ++i) {
      os << "repr[" << i << "]: " << repr.repr_[i] << "\n";
    }
    return os;
  }

  // 2^(qbit-Bbit*l) / 2^qbit
  // = 2^(-(Bbit*l))
  template <torus_concept Torus>
  static constexpr double threshold = 1.0 / (1ULL << (Bbit * l));

 private:
  // Poly isn't a numeric primitive Vector<T,Size> is built for -- see
  // trgsw.hpp's own comment.
  std::vector<Poly<UInt, N>> repr_ = std::vector<Poly<UInt, N>>(l);
};

template <typename Rlwe, typename Decomp>
  requires trlwe_concept<Rlwe> && decompose_concept<Decomp>
class GadgetTRLWE {
 public:
  // NOLINT(bugprone-easily-swappable-parameters)
  GadgetTRLWE(GadgetRepr<Rlwe, Decomp> a, GadgetRepr<Rlwe, Decomp> b)
      : a_(std::move(a)), b_(std::move(b)) {}

  // trlwe is a TRLWE or a TrlweExpr.
  template <typename In>
    requires requires(const In& in) {
      GadgetRepr<Rlwe, Decomp>(in.a());
      GadgetRepr<Rlwe, Decomp>(in.b());
    }
  explicit GadgetTRLWE(const In& trlwe) : a_(trlwe.a()), b_(trlwe.b()) {}

  [[nodiscard]]
  const GadgetRepr<Rlwe, Decomp>& a() const noexcept {
    return a_;
  }

  [[nodiscard]]
  const GadgetRepr<Rlwe, Decomp>& b() const noexcept {
    return b_;
  }

 private:
  GadgetRepr<Rlwe, Decomp> a_;
  GadgetRepr<Rlwe, Decomp> b_;
};

#endif  // TFHE_GADGET_REPR_HPP