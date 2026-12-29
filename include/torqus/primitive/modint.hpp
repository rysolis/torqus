// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_PRIMITIVE_MODINT_HPP
#define TORQUS_PRIMITIVE_MODINT_HPP

#include <cassert>
#include <concepts>
#include <cstdint>
#include <iostream>
#include <limits>
#include <type_traits>

#include "torqus/primitive/uint.hpp"
#include "torqus/primitive/word.hpp"

namespace torqus {

// P is uint64_t (wider than Word can be, e.g. when Word is uint32_t) so
// that a caller wrapping a full-width Torus value (see
// torqus/operation/bootstrap/gate_bootstrap.hpp's ModInt<Q>) can name a
// modulus up to Word's full range; mod below narrows it back down to
// Word once, at a point where P is a compile-time constant, so every
// other member keeps operating in plain Word arithmetic exactly as
// before.
template <uint64_t P, typename Word = modint_default_word_t<P>>
class ModInt {
 public:
  using raw_value_type = Word;

  static_assert(P == 0 || P <= std::numeric_limits<raw_value_type>::max(),
                "P must fit within Word, or be 0 (meaning natural "
                "wraparound at Word's own width)");

  // Above this, the sum of two reduced values can overflow Word, so
  // operator+= must also check for a carry.
  static constexpr bool add_may_carry =
      P > (std::numeric_limits<raw_value_type>::max() >> 1) + 1;

  static constexpr raw_value_type mod = static_cast<raw_value_type>(P);

  constexpr ModInt() noexcept = default;

  // raw is reduced as the integer it denotes: a negative raw maps to its
  // mathematical residue, and a raw wider than Word is reduced before it is
  // narrowed.
  template <std::integral Raw>
  constexpr explicit ModInt(Raw raw = 0) noexcept {
    using Wide = std::common_type_t<std::make_unsigned_t<Raw>, raw_value_type>;
    if constexpr (mod == 0) {
      value_ = static_cast<raw_value_type>(raw);
    } else if constexpr (std::is_signed_v<Raw>) {
      // Negated in unsigned arithmetic so that the minimum of Raw does not
      // overflow.
      const Wide magnitude =
          raw < 0 ? Wide{0} - static_cast<Wide>(raw) : static_cast<Wide>(raw);
      const auto r = static_cast<raw_value_type>(magnitude % mod);
      value_ = (raw < 0 && r != 0) ? mod - r : r;
    } else {
      value_ = static_cast<raw_value_type>(static_cast<Wide>(raw) % mod);
    }
  }

  // raw must already be below P (any raw when P is 0); it is held as is,
  // without the modulo the integer constructor computes.
  static constexpr ModInt from_reduced(raw_value_type raw) noexcept {
    assert(mod == 0 || raw < mod);
    ModInt m;
    m.value_ = raw;
    return m;
  }

  static constexpr raw_value_type raw_min() { return 0; }
  static constexpr raw_value_type raw_max() { return mod - 1; }

  constexpr explicit operator raw_value_type() const noexcept { return value_; }
  constexpr raw_value_type value() const noexcept { return value_; }

  constexpr ModInt& operator+=(const ModInt& rhs) noexcept {
    if constexpr (mod == 0) {
      value_ += rhs.value_;
    } else {
      const raw_value_type sum = value_ + rhs.value_;
      bool reduce = sum >= mod;
      if constexpr (add_may_carry) {
        // On a carry the true sum is sum + 2^bits, so sum - mod (mod
        // 2^bits) is still the reduced result.
        reduce |= sum < value_;
      }
      raw_value_type mask = -static_cast<raw_value_type>(reduce);
      value_ = sum - (mod & mask);
    }
    return *this;
  }

  // when a < b,
  // compute a - b = (a - b) + P
  constexpr ModInt& operator-=(const ModInt& rhs) noexcept {
    if constexpr (mod == 0) {
      value_ -= rhs.value_;
    } else {
      raw_value_type mask = -static_cast<raw_value_type>(value_ < rhs.value_);
      value_ -= rhs.value_;
      value_ += (mod & mask);
    }
    return *this;
  }

  constexpr bool operator==(const ModInt& other) const noexcept {
    return value_ == other.value_;
  }

  friend std::ostream& operator<<(std::ostream& os, const ModInt& m) {
    return os << m.value_;
  }

 private:
  raw_value_type value_ = 0;
};

template <uint64_t P, typename Word>
inline constexpr ModInt<P, Word> operator+(
    ModInt<P, Word> lhs, const ModInt<P, Word>& rhs) noexcept {
  return lhs += rhs;
}

template <uint64_t P, typename Word>
inline constexpr ModInt<P, Word> operator-(
    ModInt<P, Word> lhs, const ModInt<P, Word>& rhs) noexcept {
  return lhs -= rhs;
}

template <uint64_t P, typename Word>
inline constexpr ModInt<P, Word> operator-(const ModInt<P, Word>& x) noexcept {
  return ModInt<P, Word>(0) - x;
}

namespace modint_detail {

template <typename Word>
struct double_width;

template <>
struct double_width<uint32_t> {
  using type = uint64_t;
};

template <>
struct double_width<uint64_t> {
  __extension__ typedef unsigned __int128 type;
};

}  // namespace modint_detail

// lhs is read as the integer in [0, 2^w) it holds (w the bit width of
// LhsWord), so LhsWord need not be Word. The product is taken in twice Word's
// width, so it is reduced exactly for any P, not only for P dividing
// 2^(bits of Word).
template <uint64_t P, typename Word, typename LhsWord>
inline constexpr ModInt<P, Word> operator*(
    BasicUInt<LhsWord> lhs, const ModInt<P, Word>& rhs) noexcept {
  using Wide = typename modint_detail::double_width<Word>::type;
  constexpr Word mod = ModInt<P, Word>::mod;

  const auto raw = static_cast<LhsWord>(lhs);
  if constexpr (mod == 0) {
    return ModInt<P, Word>(static_cast<Word>(raw) * rhs.value());
  } else {
    const Wide prod =
        static_cast<Wide>(static_cast<Word>(raw % mod)) * rhs.value();
    return ModInt<P, Word>(static_cast<Word>(prod % mod));
  }
}

}  // namespace torqus

#endif  // TORQUS_PRIMITIVE_MODINT_HPP