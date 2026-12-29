// Copyright 2026, EmotionX Inc.
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_GATE_HOM_AND_HPP
#define TORQUS_GATE_HOM_AND_HPP

#include <cstdint>

#include "torqus/cipher/cipher.hpp"
#include "torqus/concept/backend.hpp"
#include "torqus/concept/tfhe.hpp"
#include "torqus/operation/bootstrap/gate_bootstrap.hpp"
#include "torqus/operation/leveled/add.hpp"
#include "torqus/operation/leveled/key_switch.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"
#include "torqus/structure/key/bootstrap_key.hpp"
#include "torqus/structure/key/eval_key.hpp"
#include "torqus/structure/key/key_switch_key.hpp"
#include "torqus/utility/testvector.hpp"

namespace torqus {

// Combines c1/c2 (both Lwe-shaped) into their homomorphic AND. exec takes
// an EvalKey and returns the result key-switched back to Lwe-shaped, so it
// feeds the next gate or decryption directly. The exec_impl overloads are
// the lower-level steps: the plain one returns the bootstrap's result
// before the KeySwitch, as an Extracted (see torqus/cipher/cipher.hpp), and the
// Kst-templated one has Backend fuse the KeySwitch in.
//
// Backend defaults to bootstrap::GateBootstrap (today's software
// implementation) -- a compile-time policy, not a runtime parameter, since
// which one a given Circuit should use is a build-time choice (see
// Circuit, which is what actually threads a non-default Backend down to
// here); a program can still hold software- and hardware-backed Circuit
// instances side by side, they're just different types.
//
// The bootstrap key's type is Backend's bootstrap_key_type, so a Backend
// that works on a pre-transformed key (e.g. one in the NTT domain) takes
// that key here directly.
//
// The second exec_impl overload calls Backend's own Kst-templated
// exec_impl instead (see gate_bootstrap.hpp) -- an explicit choice by the
// caller (BinaryExpansion), not something detected from Backend.
namespace gate {

template <typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename, typename> class Backend =
              bootstrap::GateBootstrap>
class HomAnd {
 public:
  using rTorus = typename Rlwe::torus_type;
  static constexpr uint32_t N = Rlwe::N;

  using Torus = typename Lwe::torus_type;
  static constexpr uint32_t n = Lwe::n;

  static constexpr uint32_t l = Decomp::l;

  static_assert(gate_backend_concept<Backend<Lwe, Rlwe, Decomp>, Lwe, Rlwe>,
                "Backend<Lwe, Rlwe, Decomp> must provide bootstrap_key_type "
                "and exec_impl(mu, tv, tlwe, bk)");

  using bootstrap_key_type =
      typename Backend<Lwe, Rlwe, Decomp>::bootstrap_key_type;

  // bk is bootstrap_key_type, or a key bootstrap_key::prepare made for
  // another polynomial multiplication, which the gate then runs with.
  template <typename Key>
    requires bootstrap_key_for<Backend<Lwe, Rlwe, Decomp>, Lwe, Rlwe, Key>
  static Extracted<Lwe, Rlwe> exec_impl(const TLWE<Torus, n>& c1,
                                        const TLWE<Torus, n>& c2,
                                        const Key& bk) {
    static constexpr Torus mu(1u, 4u);
    TRLWE<rTorus, N> tv;
    tv.b() = testvector::generate<rTorus, N>(rTorus(mu.value() >> 1u));

    TLWE<Torus, n> offset;
    offset.b() = -Torus(1u, 8u);

    TLWE<Torus, n> combined = leveled::Add<Lwe>::exec_impl(
        offset, leveled::Add<Lwe>::exec_impl(c1, c2));

    return Extracted<Lwe, Rlwe>(
        Backend<Lwe, Rlwe, Decomp>::exec_impl(mu, tv, combined, bk));
  }

  template <typename Kst, typename Key>
    requires kst_concept<Kst> &&
             bootstrap_key_for<Backend<Lwe, Rlwe, Decomp>, Lwe, Rlwe, Key>
  static TLWE<Torus, n> exec_impl(
      const TLWE<Torus, n>& c1, const TLWE<Torus, n>& c2, const Key& bk,
      const KeySwitchKey<Torus, n, Kst::t, N>& ksk) {
    static constexpr Torus mu(1u, 4u);
    TRLWE<rTorus, N> tv;
    tv.b() = testvector::generate<rTorus, N>(rTorus(mu.value() >> 1u));

    TLWE<Torus, n> offset;
    offset.b() = -Torus(1u, 8u);

    TLWE<Torus, n> combined = leveled::Add<Lwe>::exec_impl(
        offset, leveled::Add<Lwe>::exec_impl(c1, c2));

    return Backend<Lwe, Rlwe, Decomp>::template exec_impl<Kst>(mu, tv, combined,
                                                               bk, ksk);
  }

  // c1 AND c2, bootstrapped and key-switched back to Lwe-shaped: ready for
  // the next gate or for decryption.
  template <typename Kst, typename Key>
    requires bootstrap_key_for<Backend<Lwe, Rlwe, Decomp>, Lwe, Rlwe, Key>
  static TLWE<Torus, n> exec(const TLWE<Torus, n>& c1, const TLWE<Torus, n>& c2,
                             const EvalKey<Lwe, Rlwe, Decomp, Kst, Key>& evk) {
    return key_switch(exec_impl(c1, c2, evk.bootstrap_key()), evk);
  }
};

}  // namespace gate

}  // namespace torqus

#endif  // TORQUS_GATE_HOM_AND_HPP
