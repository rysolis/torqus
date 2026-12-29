// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_PRIMITIVE_WORD_HPP
#define TORQUS_PRIMITIVE_WORD_HPP

#include <cstdint>
#include <limits>
#include <type_traits>

namespace torqus {

// The word a ModTorus<QBit> is held in when its Word is not named: the
// narrower of uint32_t and uint64_t that holds QBit bits.
template <uint32_t QBit>
using torus_default_word_t =
    std::conditional_t<(QBit <= 32), uint32_t, uint64_t>;

// The word a ModInt<P> is held in when its Word is not named: uint32_t if P
// fits in it, uint64_t otherwise. P == 0 means wraparound at Word's own
// width, so it has no default.
template <uint64_t P>
struct modint_default_word {
  static_assert(P != 0,
                "ModInt<0, Word> wraps at Word's own width, so Word must be "
                "named");
  using type = std::conditional_t<(P <= std::numeric_limits<uint32_t>::max()),
                                  uint32_t, uint64_t>;
};

template <uint64_t P>
using modint_default_word_t = typename modint_default_word<P>::type;

}  // namespace torqus

#endif  // TORQUS_PRIMITIVE_WORD_HPP
