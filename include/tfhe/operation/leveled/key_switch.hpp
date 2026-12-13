// Copyright 2026, EmotionX Inc.
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_KEY_SWITCH_HPP
#define TFHE_KEY_SWITCH_HPP

#include <bit>
#include <cstdint>

#include "primitive/concept/torus.hpp"
#include "primitive/torus.hpp"
#include "primitive/uint.hpp"

#include "tfhe/concept/tfhe.hpp"
#include "tfhe/structure/ciphertext/tlwe.hpp"
#include "tfhe/structure/key/key_switch_key.hpp"

namespace tfhe::leveled {

namespace {

// Shifts happen in TorusWord (Torus's own raw_value_type), since a shift
// amount can exceed UInt's bit width once Torus is wider than UInt (see
// primitive/word.hpp).

namespace classical {

// Unsigned digits in [0, K).
template <kst_concept Params, torus_concept Torus>
UInt gadget_digit(const Torus& v, size_t i) {
  using TorusWord = typename Torus::raw_value_type;
  static constexpr uint32_t Bbit = std::bit_width(Params::K - 1);
  size_t shift = Torus::qbit - (Bbit * (i + 1));
  assert(shift <= (Torus::qbit - Bbit));

  TorusWord round = 0;
  if constexpr (Torus::qbit > Bbit * Params::t) {
    round = TorusWord{1} << (Torus::qbit - Bbit * Params::t - 1);
  }
  TorusWord w = static_cast<TorusWord>(v) + round;
  UInt::raw_value_type tmp =
      static_cast<UInt::raw_value_type>((w >> shift) & (Params::K - 1));
  return UInt(tmp);
}

}  // namespace classical

namespace balanced {

// Signed digits in [-K/2, K/2), matching gadget_repr.hpp's
// balanced::gadget_digit. Returned as a signed int so KeySwitch applies a
// negative digit by subtraction rather than a wrapped-UInt multiply, which
// is only correct when Torus and UInt share the same word width.
template <kst_concept Params, torus_concept Torus>
int32_t gadget_digit(const Torus& v, size_t i) {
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
  auto digit = static_cast<int32_t>((w >> shift) & (Params::K - 1));
  return digit - static_cast<int32_t>(Params::K / 2);
}

}  // namespace balanced

}  // namespace

template <typename SrcLwe, typename DstLwe, typename Kst>
  requires tlwe_concept<SrcLwe> && tlwe_concept<DstLwe> && kst_concept<Kst>
class KeySwitch {
 public:
  using DstTorus = typename DstLwe::torus_type;
  static constexpr uint32_t n = DstLwe::n;

  using SrcTorus = typename SrcLwe::torus_type;

  static constexpr uint32_t K = Kst::K;
  static constexpr uint32_t t = Kst::t;

  static TLWE<DstTorus, n> exec_impl(
      const TLWE<SrcTorus, SrcLwe::n>& src,
      const KeySwitchKey<DstTorus, n, t, SrcLwe::n>& ksk) {
    TLWE<DstTorus, n> dst;
    // ksk's rows are DstTorus-shaped regardless of SrcTorus.
    dst.b() = mod_switch<DstTorus>(src.b());
    for (size_t i = 0; i < SrcLwe::n; ++i) {
      DstTorus ai = mod_switch<DstTorus>(src.a()[i]);
      for (size_t j = 0; j < t; ++j) {
        int32_t d = balanced::gadget_digit<Kst>(ai, j);
        if (d > 0) {
          dst -= UInt(static_cast<UInt::raw_value_type>(d)) * ksk[i][j];
        } else if (d < 0) {
          dst += UInt(static_cast<UInt::raw_value_type>(-d)) * ksk[i][j];
        }
      }
    }
    return dst;
  }
};

}  // namespace tfhe::leveled

#endif
