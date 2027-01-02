// Copyright 2026, EmotionX Inc.
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_CIRCUIT_BINARY_EXPANSION_HPP
#define TORQUS_CIRCUIT_BINARY_EXPANSION_HPP

#include <array>
#include <bit>
#include <cstdint>
#include <stdexcept>
#include <utility>
#include <vector>

#include "torqus/cipher/cipher.hpp"
#include "torqus/concept/backend.hpp"
#include "torqus/gate/hom_and.hpp"
#include "torqus/gate/hom_and_not.hpp"
#include "torqus/operation/bootstrap/gate_bootstrap.hpp"
#include "torqus/params.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"
#include "torqus/structure/key/eval_key.hpp"

namespace torqus {

// H is the size of the one-hot output vector this expansion produces from
// k = ceil(log2(H)) Lwe-shaped bit-ciphertexts. bits[0] is the ones bit of
// the slot number: for H = 4 and bits = {b0, b1}, slot b0 + 2 * b1 is true
// and every other slot false. exec and exec_slot_impl throw
// std::invalid_argument unless bits has exactly k elements. Each slot chains
// HomAnd/HomAndNot, every step key-switched back to Lwe-shaped, so every
// output is ready for a gate or for decryption.
//
// Backend mirrors HomAnd/HomAndNot's own Backend parameter (see
// hom_and.hpp) -- this is what actually lets the H*k Bootstrap+KeySwitch
// calls in exec_slot_impl below run against a non-default (e.g. hardware)
// backend, simply by instantiating this with one.
//
// FuseKeySwitch (false by default) picks how each step's KeySwitch runs --
// true calls Backend's Kst-templated exec_impl, which fuses it into the
// bootstrap; false calls the gates' exec, which key-switches after. An
// explicit choice, not detected from Backend -- Backend must actually
// provide the Kst-templated overload when FuseKeySwitch is true.
//
// exec takes the EvalKey the gates run with. Its bootstrap key is
// Backend's bootstrap_key_type, or a key eval_key::prepare made for another
// polynomial multiplication, which the gates then run with. Evaluator
// (torqus/evaluator.hpp) holds the EvalKey and calls this.
namespace circuit {

template <uint32_t H, typename Lwe, typename Rlwe, typename Decomp,
          typename Kst,
          template <typename, typename, typename> class Backend =
              torqus::bootstrap::GateBootstrap,
          bool FuseKeySwitch = false>
struct BinaryExpansion {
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

  static constexpr uint32_t k = std::bit_width(H - 1);

  // One slot of the one-hot output. The k-step gate chain is sequential,
  // but slots are independent -- farm them across threads instead of
  // calling exec directly if needed.
  template <typename Key>
    requires bootstrap_key_for<Backend<Lwe, Rlwe, Decomp>, Lwe, Rlwe, Key>
  static Cipher<Lwe> exec_slot_impl(
      uint32_t h, const std::vector<Cipher<Lwe>>& bits,
      const EvalKey<Lwe, Rlwe, Decomp, Kst, Key>& evk) {
    using And = torqus::gate::HomAnd<Lwe, Rlwe, Decomp, Backend>;
    using AndNot = torqus::gate::HomAndNot<Lwe, Rlwe, Decomp, Backend>;

    if (bits.size() != k) {
      throw std::invalid_argument(
          "BinaryExpansion: needs exactly ceil(log2(H)) bits");
    }

    Cipher<Lwe> acc;
    acc.b() = Torus(1u, 4u);

    for (size_t i = 0; i < k; ++i) {
      const bool bit = ((h >> i) & 1u) != 0;
      if constexpr (FuseKeySwitch) {
        acc =
            bit ? And::template exec_impl<Kst>(
                      acc, bits[i], evk.bootstrap_key(), evk.key_switch_key())
                : AndNot::template exec_impl<Kst>(
                      acc, bits[i], evk.bootstrap_key(), evk.key_switch_key());
      } else {
        acc = bit ? And::exec(acc, bits[i], evk)
                  : AndNot::exec(acc, bits[i], evk);
      }
    }
    return acc;
  }

  template <typename Key>
    requires bootstrap_key_for<Backend<Lwe, Rlwe, Decomp>, Lwe, Rlwe, Key>
  static std::array<Cipher<Lwe>, H> exec(
      const std::vector<Cipher<Lwe>>& bits,
      const EvalKey<Lwe, Rlwe, Decomp, Kst, Key>& evk) {
    return exec_impl(bits, evk, std::make_index_sequence<H>{});
  }

 private:
  template <typename Key, size_t... Hs>
  static std::array<Cipher<Lwe>, H> exec_impl(
      const std::vector<Cipher<Lwe>>& bits,
      const EvalKey<Lwe, Rlwe, Decomp, Kst, Key>& evk,
      std::index_sequence<Hs...>) {
    return {exec_slot_impl(static_cast<uint32_t>(Hs), bits, evk)...};
  }
};

}  // namespace circuit

}  // namespace torqus

#endif  // TORQUS_CIRCUIT_BINARY_EXPANSION_HPP
