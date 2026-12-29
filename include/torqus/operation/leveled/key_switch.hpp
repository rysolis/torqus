// Copyright 2026, EmotionX Inc.
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_OPERATION_LEVELED_KEY_SWITCH_HPP
#define TORQUS_OPERATION_LEVELED_KEY_SWITCH_HPP

#include <bit>
#include <cassert>
#include <cstdint>

#include "torqus/primitive/concept/torus.hpp"
#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/concept/tfhe.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"
#include "torqus/structure/key/key_switch_key.hpp"

namespace torqus::leveled {

namespace key_switch_detail {

// Shifts happen in TorusWord (Torus's own raw_value_type).

namespace classical {

// Unsigned digits in [0, K).
template <kst_concept Params, torus_concept Torus>
uint_for_t<Torus> gadget_digit(const Torus& v, size_t i) {
  using TorusWord = typename Torus::raw_value_type;
  static constexpr uint32_t Bbit = std::bit_width(Params::K - 1);
  size_t shift = Torus::qbit - (Bbit * (i + 1));
  assert(shift <= (Torus::qbit - Bbit));

  TorusWord round = 0;
  if constexpr (Torus::qbit > Bbit * Params::t) {
    round = TorusWord{1} << (Torus::qbit - Bbit * Params::t - 1);
  }
  TorusWord w = static_cast<TorusWord>(v) + round;
  return uint_for_t<Torus>((w >> shift) & (Params::K - 1));
}

}  // namespace classical

namespace balanced {

// Digits in [-K/2, K/2), as gadget_repr.hpp's balanced::gadget_digit
// computes them: a negative digit -c is held as 2^w - c.
template <kst_concept Params, torus_concept Torus>
uint_for_t<Torus> gadget_digit(const Torus& v, size_t i) {
  using TorusWord = typename Torus::raw_value_type;
  static constexpr uint32_t Bbit = std::bit_width(Params::K - 1);
  size_t shift = Torus::qbit - (Bbit * (i + 1));
  assert(shift <= (Torus::qbit - Bbit));

  TorusWord round = 0;
  if constexpr (Torus::qbit > Bbit * Params::t) {
    round = TorusWord{1} << (Torus::qbit - Bbit * Params::t - 1);
  }
  TorusWord offset = 0;
  for (size_t j = 0; j < Params::t; ++j) {
    offset += static_cast<TorusWord>(Params::K / 2)
              << (Torus::qbit - (Bbit * (j + 1)));
  }
  TorusWord w = static_cast<TorusWord>(v) + offset + round;
  TorusWord digit = (w >> shift) & (Params::K - 1);
  return uint_for_t<Torus>(
      static_cast<TorusWord>(digit - TorusWord{Params::K / 2}));
}

}  // namespace balanced

}  // namespace key_switch_detail

template <typename SrcLwe, typename DstLwe, typename Kst>
  requires tlwe_concept<SrcLwe> && tlwe_concept<DstLwe> && kst_concept<Kst>
class KeySwitch {
 public:
  using DstTorus = typename DstLwe::torus_type;
  static constexpr uint32_t n = DstLwe::n;

  using SrcTorus = typename SrcLwe::torus_type;

  static constexpr uint32_t K = Kst::K;
  static constexpr uint32_t t = Kst::t;
  static constexpr uint32_t Kbit = std::bit_width(K - 1);
  static_assert(DstTorus::qbit >= Kbit * t,
                "Torus qbit must be greater than or equal to Kbit * t");

  static TLWE<DstTorus, n> exec_impl(
      const TLWE<SrcTorus, SrcLwe::n>& src,
      const KeySwitchKey<DstTorus, n, t, SrcLwe::n>& ksk) {
    TLWE<DstTorus, n> dst;
    // ksk's rows are DstTorus-shaped regardless of SrcTorus.
    dst.b() = mod_switch<DstTorus>(src.b());
    for (size_t i = 0; i < SrcLwe::n; ++i) {
      DstTorus ai = mod_switch<DstTorus>(src.a()[i]);
      for (size_t j = 0; j < t; ++j) {
        dst -=
            key_switch_detail::balanced::gadget_digit<Kst>(ai, j) * ksk[i][j];
      }
    }
    return dst;
  }
};

}  // namespace torqus::leveled

#endif  // TORQUS_OPERATION_LEVELED_KEY_SWITCH_HPP
