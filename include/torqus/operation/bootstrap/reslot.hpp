// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_OPERATION_BOOTSTRAP_RESLOT_HPP
#define TORQUS_OPERATION_BOOTSTRAP_RESLOT_HPP

#include <cstdint>

#include "torqus/concept/backend.hpp"
#include "torqus/concept/tfhe.hpp"
#include "torqus/operation/bootstrap/gate_bootstrap.hpp"
#include "torqus/operation/leveled/add.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"
#include "torqus/structure/key/bootstrap_key.hpp"
#include "torqus/structure/key/key_switch_key.hpp"
#include "torqus/utility/testvector.hpp"

namespace torqus {

// Bootstraps `c` (Lwe-shaped) to fresh noise while moving its value from a
// 1/InResolution step to a 1/OutResolution step -- e.g. a ciphertext lifted
// on a Dial<2> (ticks at 0 and 1/2) that needs to move onto a Dial<4>
// (ticks at 0 and 1/4) before feeding into
// torqus::gate::HomAnd/HomOr/HomAndNot/HomXor. InResolution == OutResolution is
// a pure noise refresh with no value change. Same Lwe-in/Rlwe-out shape those
// gates have -- see HomAnd.
//
// GateBootstrap's test vector (testvector::generate) always splits at
// exactly 1/4 and 3/4 of the circle, classifying a message as the negative
// half centered on 0 or the positive half centered on 1/2 -- it has no
// separate threshold parameter. So rather than just offsetting the input
// (which only shifts where 0/mu_in land, without changing how far apart
// they are), this first scales the input up by InResolution/2 -- via
// repeated self-addition, since no scalar-multiply leveled op exists -- so
// its two possible values become exactly {0, 1/2}: dead center of each
// half, for maximum noise margin. No offset is then needed at all.
//
// Backend defaults to bootstrap::GateBootstrap -- see HomAnd's own doc
// comment for why this is a compile-time policy.
namespace bootstrap {

template <typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename, typename> class Backend = GateBootstrap>
class Reslot {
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
  // another polynomial multiplication, which this then runs with.
  template <uint32_t InResolution, uint32_t OutResolution, typename Key>
    requires bootstrap_key_for<Backend<Lwe, Rlwe, Decomp>, Lwe, Rlwe, Key>
  static TLWE<rTorus, N> exec_impl(const TLWE<Torus, n>& c, const Key& bk) {
    static_assert(InResolution % 2 == 0,
                  "Reslot needs InResolution/2 doublings of the input to "
                  "land its true value exactly on 1/2; an odd InResolution "
                  "can't reach that by repeated self-addition");
    constexpr uint32_t scale = InResolution / 2;
    static constexpr rTorus mu_out(1u, OutResolution);

    TRLWE<rTorus, N> tv;
    tv.b() = testvector::generate<rTorus, N>(rTorus(mu_out.value() >> 1u));

    TLWE<Torus, n> scaled = c;
    for (uint32_t i = 1; i < scale; ++i) {
      scaled = leveled::Add<Lwe>::exec_impl(scaled, c);
    }

    return Backend<Lwe, Rlwe, Decomp>::exec_impl(mu_out, tv, scaled, bk);
  }

  // Same as above, but calls Backend's own Kst-templated exec_impl
  // instead (see gate_bootstrap.hpp), returning the Lwe-dimension result
  // directly. An explicit choice by the caller (circuit::Reslot), not
  // detected from Backend -- Backend must actually provide this overload.
  template <uint32_t InResolution, uint32_t OutResolution, typename Kst,
            typename Key>
    requires kst_concept<Kst> &&
             bootstrap_key_for<Backend<Lwe, Rlwe, Decomp>, Lwe, Rlwe, Key>
  static TLWE<Torus, n> exec_impl(
      const TLWE<Torus, n>& c, const Key& bk,
      const KeySwitchKey<Torus, n, Kst::t, N>& ksk) {
    static_assert(InResolution % 2 == 0,
                  "Reslot needs InResolution/2 doublings of the input to "
                  "land its true value exactly on 1/2; an odd InResolution "
                  "can't reach that by repeated self-addition");
    constexpr uint32_t scale = InResolution / 2;
    static constexpr rTorus mu_out(1u, OutResolution);

    TRLWE<rTorus, N> tv;
    tv.b() = testvector::generate<rTorus, N>(rTorus(mu_out.value() >> 1u));

    TLWE<Torus, n> scaled = c;
    for (uint32_t i = 1; i < scale; ++i) {
      scaled = leveled::Add<Lwe>::exec_impl(scaled, c);
    }

    return Backend<Lwe, Rlwe, Decomp>::template exec_impl<Kst>(mu_out, tv,
                                                               scaled, bk, ksk);
  }
};

}  // namespace bootstrap

}  // namespace torqus

#endif  // TORQUS_OPERATION_BOOTSTRAP_RESLOT_HPP
