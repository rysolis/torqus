// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_STRUCTURE_GADGET_GADGET_REPR_HPP
#define TORQUS_STRUCTURE_GADGET_GADGET_REPR_HPP

#include <bit>
#include <bitset>
#include <cassert>
#include <concepts>
#include <cstdint>
#include <iostream>
#include <vector>

#include "torqus/primitive/concept/torus.hpp"
#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly.hpp"

#include "torqus/concept/tfhe.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"

namespace torqus {

namespace gadget_repr_detail {

// The functions below work in TorusWord (Torus's own raw_value_type), and
// a digit is a uint_for_t<Torus>, a BasicUInt of that same word.

namespace classical {

template <decompose_concept Params, torus_concept Torus>
uint_for_t<Torus> gadget_digit(const Torus& v, size_t i) {
  using TorusWord = typename Torus::raw_value_type;
  static constexpr uint32_t Bbit = std::bit_width(Params::B - 1);
  size_t shift = Torus::qbit - (Bbit * (i + 1));
  assert(shift <= (Torus::qbit - Bbit));

  TorusWord w = static_cast<TorusWord>(v);
  return uint_for_t<Torus>((w >> shift) & (Params::B - 1));
}

// B/l taken as explicit values (not a Decomp-shaped Params type) so this
// is reusable by any base/level pair, e.g. kst_params's K/t
// (key_switch.hpp's own gadget_digit above is the same algorithm under
// that naming).
template <uint32_t B, uint32_t l, torus_concept Torus, uint32_t N>
Torus reconstruct(const std::vector<Poly<uint_for_t<Torus>, N>>& repr,
                  size_t j) {
  using TorusWord = typename Torus::raw_value_type;
  static constexpr uint32_t Bbit = std::bit_width(B - 1);

  TorusWord m = 0;
  for (size_t i = 0; i < l; ++i) {
    size_t shift = Torus::qbit - (Bbit * (i + 1));
    assert(shift <= (Torus::qbit - Bbit));
    m |= static_cast<TorusWord>(repr[i][j]) << shift;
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
uint_for_t<Torus> gadget_digit(const Torus& v, size_t i) {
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
  return uint_for_t<Torus>(
      static_cast<TorusWord>(digit - TorusWord{Params::B / 2}));
}

template <typename Rlwe, typename Decomp, torus_concept Torus>
  requires trlwe_concept<Rlwe> && decompose_concept<Decomp>
Torus reconstruct(const std::vector<Poly<uint_for_t<Torus>, Rlwe::N>>& repr,
                  size_t j) {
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

    auto v = static_cast<TorusWord>(repr[i][j]);
    TorusWord digit = (v + (B / 2)) & (B - 1);
    m |= digit << shift;
  }
  m -= offset;
  return Torus(m);
}

}  // namespace balanced

}  // namespace gadget_repr_detail

template <typename Rlwe, typename Decomp>
  requires trlwe_concept<Rlwe> && decompose_concept<Decomp>
class GadgetRepr {
 public:
  static constexpr uint32_t N = Rlwe::N;

  // A digit, in the word of Rlwe's Torus.
  using digit_type = uint_for_t<typename Rlwe::torus_type>;

  static constexpr uint32_t l = Decomp::l;
  static constexpr uint32_t B = Decomp::B;
  static constexpr uint32_t Bbit = std::bit_width(B - 1);

  // poly is a Poly<Torus, N> or a coefficient expression evaluating to one;
  // each coefficient is read once. Torus is Rlwe's torus_type.
  template <typename P>
    requires std::same_as<typename P::value_type, typename Rlwe::torus_type> &&
             (P::size() == N)
  explicit GadgetRepr(const P& poly) {
    using Torus = typename P::value_type;
    static_assert(Torus::qbit >= Bbit * l,
                  "Torus qbit must be greater than or equal to Bbit * l");
    for (size_t j = 0; j < N; ++j) {
      const auto coeff = static_cast<Torus>(poly[j]);
      for (size_t i = 0; i < l; ++i) {
        repr_[i][j] =
            gadget_repr_detail::balanced::gadget_digit<Decomp>(coeff, i);
      }
    }
  }

  template <typename Torus>
    requires std::same_as<uint_for_t<Torus>, digit_type>
  inline Poly<Torus, N> reconstruct() const {
    Poly<Torus, N> poly;

    for (size_t j = 0; j < N; ++j) {
      poly[j] = gadget_repr_detail::balanced::reconstruct<Rlwe, Decomp, Torus>(
          repr_, j);
    }

    return poly;
  }

  Poly<digit_type, N>& operator[](size_t idx) noexcept { return repr_[idx]; }
  const Poly<digit_type, N>& operator[](size_t idx) const noexcept {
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
  std::vector<Poly<digit_type, N>> repr_ = std::vector<Poly<digit_type, N>>(l);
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

}  // namespace torqus

#endif  // TORQUS_STRUCTURE_GADGET_GADGET_REPR_HPP