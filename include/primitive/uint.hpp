// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef PRIMITIVE_UINT_HPP
#define PRIMITIVE_UINT_HPP

#include <cassert>
#include <concepts>
#include <cstdint>
#include <iostream>
#include <limits>

#include "primitive/word.hpp"

// An unsigned integer held in Word, multiplied into a Torus or ModInt of the
// same Word (see uint_for_t). Values are residues modulo 2^w (w the bit
// width of Word), so a negative digit -d is held as 2^w - d.
template <std::unsigned_integral Word>
class BasicUInt {
 public:
  using raw_value_type = Word;

  explicit BasicUInt() noexcept = default;

  template <std::integral Raw>
    requires std::convertible_to<Raw, raw_value_type>
  constexpr explicit BasicUInt(Raw raw = 0) noexcept
      : value_(static_cast<raw_value_type>(raw)) {}

  static constexpr raw_value_type raw_min() { return 0; }
  static constexpr raw_value_type raw_max() {
    return std::numeric_limits<raw_value_type>::max();
  }

  constexpr explicit operator raw_value_type() const noexcept { return value_; }

  inline constexpr BasicUInt& operator+=(const BasicUInt& rhs) {
    if (value_ > std::numeric_limits<raw_value_type>::max() - rhs.value_) {
      throw std::overflow_error("BasicUInt addition overflow");
    }
    value_ += rhs.value_;
    return *this;
  }

  inline constexpr BasicUInt& operator-=(const BasicUInt& rhs) {
    if (value_ < rhs.value_) {
      throw std::underflow_error("BasicUInt subtraction underflow");
    }
    value_ -= rhs.value_;
    return *this;
  }

  constexpr bool operator==(const BasicUInt& other) const noexcept {
    return value_ == other.value_;
  }

  friend std::ostream& operator<<(std::ostream& os, const BasicUInt& u) {
    return os << u.value_;
  }

 private:
  raw_value_type value_ = 0;
};

template <typename Word>
inline constexpr BasicUInt<Word> operator+(BasicUInt<Word> lhs,
                                           const BasicUInt<Word>& rhs) {
  return lhs += rhs;
}

template <typename Word>
inline constexpr BasicUInt<Word> operator-(BasicUInt<Word> lhs,
                                           const BasicUInt<Word>& rhs) {
  return lhs -= rhs;
}

using UInt = BasicUInt<torqus_default_word_t>;

// The BasicUInt that multiplies a T: one of T's own word when T is held in
// an unsigned word (ModTorus, ModInt), UInt otherwise (dbl::Torus).
template <typename T>
struct uint_for {
  using type = UInt;
};

template <typename T>
  requires std::unsigned_integral<typename T::raw_value_type>
struct uint_for<T> {
  using type = BasicUInt<typename T::raw_value_type>;
};

template <typename T>
using uint_for_t = typename uint_for<T>::type;

#endif  // PRIMITIVE_UINT_HPP