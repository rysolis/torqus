// Copyright 2026, EmotionX Inc.
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_OPERATION_BOOTSTRAP_GATE_BOOTSTRAP_HPP
#define TORQUS_OPERATION_BOOTSTRAP_GATE_BOOTSTRAP_HPP

#include <cstdint>
#include <limits>

#include "torqus/primitive/modint.hpp"
#include "torqus/primitive/torus.hpp"

#include "torqus/algebra/vector.hpp"

#include "torqus/concept/tfhe.hpp"
#include "torqus/math/modswitch.hpp"
#include "torqus/operation/bootstrap/blindrotate.hpp"
#include "torqus/operation/bootstrap/primitives/external_product.hpp"
#include "torqus/operation/leveled/add.hpp"
#include "torqus/operation/leveled/key_switch.hpp"
#include "torqus/operation/leveled/sample_extract.hpp"
#include "torqus/params.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"
#include "torqus/structure/key/bootstrap_key.hpp"
#include "torqus/structure/key/key_switch_key.hpp"

namespace torqus {

// Overloads mod_switch (torqus/math/modswitch.hpp) for a Torus argument:
// wraps it as a ModInt over its own modulus 2^QBit (0 standing in when
// that doesn't fit in Word -- see ModInt's "mod == 0" convention) and
// hands it to the ModInt-taking mod_switch, which is all that function
// knows about. Lives here rather than in modswitch.hpp itself so that
// file stays Torus-agnostic; ADL/argument-type overload resolution picks
// this one whenever the caller passes a ModTorus.
template <uint64_t M, uint32_t QBit, typename Word>
constexpr ModInt<M> mod_switch(const ModTorus<QBit, Word>& t) {
  // 1 << QBit and the ModInt mod_switch compute in uint64_t.
  static_assert(std::numeric_limits<Word>::digits <= 64,
                "mod_switch computes in uint64_t");
  constexpr uint64_t N = QBit == std::numeric_limits<Word>::digits
                             ? uint64_t{0}
                             : uint64_t{1} << QBit;
  return mod_switch<M>(ModInt<N, Word>(t.value()));
}

namespace bootstrap {

// ExtProd is the external product inside BlindRotate's CMux. To change only
// the polynomial multiplication, keep the default and give the gate a key
// from bootstrap_key::prepare. Replace ExtProd to change the external
// product itself; it decides bootstrap_key_type. Gates and circuits take a
// Backend with exactly <Lwe, Rlwe, Decomp>, so pass it through an alias:
//   template <typename L, typename R, typename D>
//   using MyGateBootstrap = BasicGateBootstrap<L, R, D, MyExternalProduct>;
template <typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename> class ExtProd>
class BasicGateBootstrap {
 public:
  using Torus = typename Lwe::torus_type;
  static constexpr uint32_t n = Lwe::n;

  using rTorus = typename Rlwe::torus_type;
  static constexpr uint32_t N = Rlwe::N;
  static constexpr uint32_t M = 2 * N;

  static constexpr uint32_t l = Decomp::l;

  using bootstrap_key_type =
      typename BlindRotate<Lwe, Rlwe, Decomp, ExtProd>::bootstrap_key_type;

  // Bootstrap only -- returns the Rlwe-dimension result. KeySwitch is the
  // caller's job (see the gates' exec(), which key-switches after it).
  // Key is bootstrap_key_type, or any key BlindRotate takes with ExtProd
  // (e.g. one bootstrap_key::prepare made for another polynomial
  // multiplication).
  template <typename Key>
    requires requires(const TRLWE<rTorus, N>& tv,
                      const Vector<ModInt<M>, n + 1>& amount, const Key& bk) {
      BlindRotate<Lwe, Rlwe, Decomp, ExtProd>::exec_impl(tv, amount, bk);
    }
  static TLWE<rTorus, N> exec_impl(const rTorus mu, const TRLWE<rTorus, N>& tv,
                                   const TLWE<Torus, n>& tlwe, const Key& bk) {
    // convert TLWE to Vector<ModInt<M>>
    Vector<ModInt<M>, n + 1> amount;
    for (size_t i = 0; i < n; ++i) {
      amount[i] = mod_switch<M>(tlwe.a()[i]);
    }
    amount[n] = mod_switch<M>(tlwe.b());

    // BlindRotate
    TRLWE<rTorus, N> rot =
        BlindRotate<Lwe, Rlwe, Decomp, ExtProd>::exec_impl(tv, amount, bk);

    // prepare offset
    TLWE<rTorus, N> offset;
    offset.b() = rTorus(mu.value() / 2);

    return leveled::Add<Rlwe>::exec_impl(
        offset, leveled::SampleExtract<Lwe, Rlwe>::exec_impl(rot, 0));
  }

  // Bootstrap, then an immediate KeySwitch -- returns the Lwe-dimension
  // result directly instead of leaving the KeySwitch for the caller.
  // Opt-in: a caller (HomAnd/HomAndNot/BinaryExpansion/Reslot) reaches this
  // only by explicitly supplying Kst, same as calling this one and not the
  // plain overload above is itself the opt-in.
  template <typename Kst, typename Key>
    requires kst_concept<Kst> &&
             requires(const rTorus mu, const TRLWE<rTorus, N>& tv,
                      const TLWE<Torus, n>& tlwe,
                      const Key& bk) { exec_impl(mu, tv, tlwe, bk); }
  static TLWE<Torus, n> exec_impl(
      const rTorus mu, const TRLWE<rTorus, N>& tv, const TLWE<Torus, n>& tlwe,
      const Key& bk, const KeySwitchKey<Torus, n, Kst::t, N>& ksk) {
    return leveled::KeySwitch<ExtractedLwe<Rlwe>, Lwe, Kst>::exec_impl(
        exec_impl(mu, tv, tlwe, bk), ksk);
  }
};

template <typename Lwe, typename Rlwe, typename Decomp>
using GateBootstrap = BasicGateBootstrap<Lwe, Rlwe, Decomp, ExternalProduct>;

}  // namespace bootstrap

}  // namespace torqus

#endif  // TORQUS_OPERATION_BOOTSTRAP_GATE_BOOTSTRAP_HPP
