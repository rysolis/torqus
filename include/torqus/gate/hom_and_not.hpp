// Copyright 2026, EmotionX Inc.
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_GATE_HOM_AND_NOT_HPP
#define TORQUS_GATE_HOM_AND_NOT_HPP

#include <cstdint>

#include "torqus/cipher/cipher.hpp"
#include "torqus/concept/backend.hpp"
#include "torqus/concept/tfhe.hpp"
#include "torqus/operation/bootstrap/gate_bootstrap.hpp"
#include "torqus/operation/leveled/add.hpp"
#include "torqus/operation/leveled/key_switch.hpp"
#include "torqus/operation/leveled/sub.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"
#include "torqus/structure/key/bootstrap_key.hpp"
#include "torqus/structure/key/eval_key.hpp"
#include "torqus/structure/key/key_switch_key.hpp"
#include "torqus/utility/testvector.hpp"

namespace torqus {

// Combines c1/c2 (both Lwe-shaped) into their homomorphic ANDNOT (c1 AND
// NOT c2), the same Lwe-in/Rlwe-out shape HomAnd has -- see HomAnd.
//
// Backend defaults to bootstrap::GateBootstrap -- see HomAnd's own doc
// comment for why this is a compile-time policy, and for the second
// exec_impl overload below.
namespace gate {

template <typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename, typename> class Backend =
              bootstrap::GateBootstrap>
class HomAndNot {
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
    offset.b() = Torus(1u, 8u);

    TLWE<Torus, n> combined = leveled::Add<Lwe>::exec_impl(
        offset, leveled::Sub<Lwe>::exec_impl(c1, c2));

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
    offset.b() = Torus(1u, 8u);

    TLWE<Torus, n> combined = leveled::Add<Lwe>::exec_impl(
        offset, leveled::Sub<Lwe>::exec_impl(c1, c2));

    return Backend<Lwe, Rlwe, Decomp>::template exec_impl<Kst>(mu, tv, combined,
                                                               bk, ksk);
  }

  // c1 AND-NOT c2, bootstrapped and key-switched back to Lwe-shaped: ready for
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

#endif  // TORQUS_GATE_HOM_AND_NOT_HPP
