// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_CIPHER_DIAL_HPP
#define TORQUS_CIPHER_DIAL_HPP

#include <bit>
#include <concepts>
#include <cstdint>
#include <stdexcept>

#include "torqus/primitive/concept/torus.hpp"
#include "torqus/primitive/torus.hpp"

namespace torqus {

// Torus types shaped like ModTorus<QBit, Word>: a (numerator, denominator)
// constructor, a raw_value_type, and a qbit -- what Dial below needs to work
// in exact integer arithmetic.
template <typename Torus>
concept modtorus_concept = torus_concept<Torus> && requires(uint32_t i) {
  typename Torus::raw_value_type;
  { Torus::qbit } -> std::convertible_to<uint32_t>;
  Torus(i, i);
};

// Dial<Resolution> looks at a Torus value through Resolution ticks evenly
// spaced around the circle: tick i sits at i / Resolution.
//
// Build one at a tick to encrypt it, or around a decrypted value to read off
// its tick:
//
//   const Dial<4> one(true);
//   auto bit = encryptor.encrypt(one);
//   uint32_t tick = Dial<4>(decryptor.decrypt(bit)).index();
//
// A decrypted value carries noise, so it sits a little off its tick; it still
// reads as that tick while the noise stays within margin(), half the distance
// between two ticks. A Dial built around a decrypted value keeps only the
// nearest tick, never the noisy value: the noise reveals a linear equation in
// the secret key, and enough of them give the key away.
//
// Read a decrypted value through the Dial it was encrypted on (or the one a
// Reslot moved it onto). A Dial with more ticks splits the noise between
// them, so its index() reveals the noise's upper bits.
//
// The gates (torqus/gate/Hom*) look at their inputs through a Dial<4> and use
// only ticks 0 and 1 (0 and 1/4 of the circle): they add two messages and
// compare against one fixed boundary, so each message has to stay within
// half the circle. Reslot moves a value onto a dial with a different number
// of ticks.
//
// The value is kept as a 64-bit Torus, so a value from any Torus up to 64
// bits is read with the same integer rounding.
template <uint32_t Resolution>
class Dial {
 public:
  static_assert(Resolution > 0, "Dial needs at least one tick");

  static constexpr uint32_t resolution = Resolution;

  using value_type = ModTorus<64, uint64_t>;

  // The value at tick `index`. Accepts bool, so Dial<4>(true) is tick 1.
  constexpr explicit Dial(uint32_t index)
      : value_(checked(index), Resolution) {}

  // The tick nearest `value`, e.g. one fresh out of decrypt().
  template <modtorus_concept Torus>
  constexpr explicit Dial(Torus value)
      : value_(nearest_tick(widen(value)), Resolution) {}

  // The value at this Dial's tick.
  constexpr const value_type& value() const { return value_; }

  constexpr uint32_t index() const { return nearest_tick(value_.value()); }

  // Half the distance between two ticks: the largest noise that still reads
  // as the intended tick.
  template <modtorus_concept Torus>
  static constexpr Torus margin() {
    return Torus(1u, 2u * Resolution);
  }

 private:
  static constexpr uint32_t checked(uint32_t index) {
    if (index >= Resolution) {
      throw std::out_of_range("Dial: index is not below Resolution");
    }
    return index;
  }

  // value as a fraction of 2^64.
  template <modtorus_concept Torus>
  static constexpr uint64_t widen(Torus value) {
    static_assert(Torus::qbit <= 64, "Torus wider than 64 bits");
    return static_cast<uint64_t>(value.value()) << (64 - Torus::qbit);
  }

  // The tick nearest raw / 2^64, floor(raw * Resolution / 2^64 + 1/2) mod
  // Resolution, from the 96-bit product raw * Resolution built as a (hi, low)
  // pair of 64-bit words.
  static constexpr uint32_t nearest_tick(uint64_t raw) {
    const uint64_t a = (raw >> 32) * Resolution;
    const uint64_t b = (raw & 0xFFFFFFFFu) * Resolution;

    const uint64_t a_low = a << 32;
    const uint64_t low = a_low + b;
    uint64_t hi = (a >> 32) + (low < a_low ? 1 : 0);

    const uint64_t rounded = low + (uint64_t{1} << 63);
    hi += rounded < low ? 1 : 0;

    return static_cast<uint32_t>(hi % Resolution);
  }

  value_type value_;
};

// The value at a Dial's tick, as a Torus with fewer bits: the low bits are
// dropped, so a tick lands where Torus(index, Resolution) puts it.
template <modtorus_concept Torus, uint32_t Resolution>
constexpr Torus to_torus(const Dial<Resolution>& dial) {
  static_assert(
      Torus::qbit > static_cast<uint32_t>(std::bit_width(Resolution - 1)),
      "Resolution has more ticks than this Torus can tell apart");
  return Torus(dial.value().value() >> (64 - Torus::qbit));
}

}  // namespace torqus

#endif  // TORQUS_CIPHER_DIAL_HPP
