// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_CIRCUIT_RESLOT_HPP
#define TFHE_CIRCUIT_RESLOT_HPP

#include "tfhe/cipher/cipher.hpp"
#include "tfhe/concept/backend.hpp"
#include "tfhe/operation/bootstrap/gate_bootstrap.hpp"
#include "tfhe/operation/bootstrap/reslot.hpp"
#include "tfhe/operation/leveled/key_switch.hpp"
#include "tfhe/structure/ciphertext/tlwe.hpp"
#include "tfhe/structure/key/eval_key.hpp"

// Wraps tfhe::bootstrap::Reslot<InResolution, OutResolution>: exec() takes
// an Lwe-shaped ciphertext and returns it bootstrapped onto the new dial and
// key-switched back to Lwe-shaped, ready for a gate or for decryption.
//
// Backend defaults to bootstrap::GateBootstrap -- see HomAnd's own doc
// comment (tfhe/gate/hom_and.hpp) for why this is a compile-time policy.
// FuseKeySwitch (false by default) picks how the KeySwitch runs -- true
// calls Backend's Kst-templated exec_impl, which fuses it into the
// bootstrap; false bootstraps with the plain one and key-switches after.
// An explicit choice, not detected from Backend -- Backend must actually
// provide the Kst-templated overload when FuseKeySwitch is true.
//
// exec takes the EvalKey to run with. Its bootstrap key is Backend's
// bootstrap_key_type, or a key eval_key::prepare made for another polynomial
// multiplication, which the bootstrap then runs with. Evaluator
// (tfhe/evaluator.hpp) holds the EvalKey and calls this.
namespace tfhe::circuit {

template <uint32_t InResolution, uint32_t OutResolution, typename Lwe,
          typename Rlwe, typename Decomp, typename Kst,
          template <typename, typename, typename> class Backend =
              tfhe::bootstrap::GateBootstrap,
          bool FuseKeySwitch = false>
struct Reslot {
  using Torus = typename Lwe::torus_type;
  static constexpr uint32_t n = Lwe::n;

  using rTorus = typename Rlwe::torus_type;
  static constexpr uint32_t N = Rlwe::N;

  static constexpr uint32_t l = Decomp::l;

  static_assert(gate_backend_concept<Backend<Lwe, Rlwe, Decomp>, Lwe, Rlwe>,
                "Backend<Lwe, Rlwe, Decomp> must provide bootstrap_key_type "
                "and exec_impl(mu, tv, tlwe, bk)");

  using bootstrap_key_type =
      typename Backend<Lwe, Rlwe, Decomp>::bootstrap_key_type;

  template <typename Key>
    requires bootstrap_key_for<Backend<Lwe, Rlwe, Decomp>, Lwe, Rlwe, Key>
  static Cipher<Lwe> exec(const Cipher<Lwe>& bit,
                          const EvalKey<Lwe, Rlwe, Decomp, Kst, Key>& evk) {
    using Bootstrap = tfhe::bootstrap::Reslot<Lwe, Rlwe, Decomp, Backend>;
    if constexpr (FuseKeySwitch) {
      return Bootstrap::template exec_impl<InResolution, OutResolution, Kst>(
          bit, evk.bootstrap_key(), evk.key_switch_key());
    } else {
      return tfhe::leveled::KeySwitch<ExtractedLwe<Rlwe>, Lwe, Kst>::exec_impl(
          Bootstrap::template exec_impl<InResolution, OutResolution>(
              bit, evk.bootstrap_key()),
          evk.key_switch_key());
    }
  }
};

}  // namespace tfhe::circuit

#endif  // TFHE_CIRCUIT_RESLOT_HPP
