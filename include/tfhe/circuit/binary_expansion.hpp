// Copyright 2026, EmotionX Inc.
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_BINARY_EXPANSION_HPP
#define TFHE_BINARY_EXPANSION_HPP

#include <array>
#include <bit>
#include <cstdint>
#include <utility>
#include <vector>

#include "tfhe/cipher/cipher.hpp"
#include "tfhe/concept/backend.hpp"
#include "tfhe/gate/hom_and.hpp"
#include "tfhe/gate/hom_and_not.hpp"
#include "tfhe/operation/bootstrap/gate_bootstrap.hpp"
#include "tfhe/params.hpp"
#include "tfhe/structure/ciphertext/tlwe.hpp"
#include "tfhe/structure/key/eval_key.hpp"

// H is the size of the one-hot output vector this expansion produces from
// k = ceil(log2(H)) Lwe-shaped input bit-ciphertexts. Each slot chains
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
// Takes the EvalKey the gates run with. Key is its bootstrap key's type:
// Backend's bootstrap_key_type by default, or a key eval_key::prepare made
// for another polynomial multiplication, which the gates then run with;
// make_binary_expansion below fills it in from the EvalKey. Holds a raw
// pointer to the EvalKey (not a copy) -- it must outlive this
// BinaryExpansion.
namespace tfhe::circuit {

template <
    uint32_t H, typename Lwe, typename Rlwe, typename Decomp, typename Kst,
    template <typename, typename, typename> class Backend =
        tfhe::bootstrap::GateBootstrap,
    bool FuseKeySwitch = false,
    typename Key = typename Backend<Lwe, Rlwe, Decomp>::bootstrap_key_type>
  requires bootstrap_key_for<Backend<Lwe, Rlwe, Decomp>, Lwe, Rlwe, Key>
class BinaryExpansion {
 public:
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
  using eval_key_type = EvalKey<Lwe, Rlwe, Decomp, Kst, Key>;

  static constexpr uint32_t k = std::bit_width(H - 1);

  BinaryExpansion() = default;
  explicit BinaryExpansion(const eval_key_type& evk) : evk_(&evk) {}

  // One slot of the one-hot output. The k-step gate chain is sequential,
  // but slots are independent -- farm them across threads instead of
  // calling exec directly if needed.
  Cipher<Lwe> exec_slot_impl(uint32_t h,
                             const std::vector<Cipher<Lwe>>& v) const {
    using And = tfhe::gate::HomAnd<Lwe, Rlwe, Decomp, Backend>;
    using AndNot = tfhe::gate::HomAndNot<Lwe, Rlwe, Decomp, Backend>;

    Cipher<Lwe> acc;
    acc.b() = Torus(1u, 4u);

    for (size_t i = 0; i < k; ++i) {
      const bool bit = ((h >> i) & 1u) != 0;
      if constexpr (FuseKeySwitch) {
        acc =
            bit ? And::template exec_impl<Kst>(acc, v[i], evk_->bootstrap_key(),
                                               evk_->key_switch_key())
                : AndNot::template exec_impl<Kst>(
                      acc, v[i], evk_->bootstrap_key(), evk_->key_switch_key());
      } else {
        acc =
            bit ? And::exec(acc, v[i], *evk_) : AndNot::exec(acc, v[i], *evk_);
      }
    }
    return acc;
  }

  std::array<Cipher<Lwe>, H> exec(const std::vector<Cipher<Lwe>>& v) const {
    return exec_impl(v, std::make_index_sequence<H>{});
  }

 private:
  template <size_t... Hs>
  std::array<Cipher<Lwe>, H> exec_impl(const std::vector<Cipher<Lwe>>& v,
                                       std::index_sequence<Hs...>) const {
    return {exec_slot_impl(static_cast<uint32_t>(Hs), v)...};
  }

  const eval_key_type* evk_ = nullptr;
};

// BinaryExpansion running with the given EvalKey, whichever polynomial
// multiplication its bootstrap key is for.
template <uint32_t H,
          template <typename, typename, typename> class Backend =
              tfhe::bootstrap::GateBootstrap,
          bool FuseKeySwitch = false, typename Lwe, typename Rlwe,
          typename Decomp, typename Kst, typename Key>
BinaryExpansion<H, Lwe, Rlwe, Decomp, Kst, Backend, FuseKeySwitch, Key>
make_binary_expansion(const EvalKey<Lwe, Rlwe, Decomp, Kst, Key>& evk) {
  return BinaryExpansion<H, Lwe, Rlwe, Decomp, Kst, Backend, FuseKeySwitch,
                         Key>(evk);
}

}  // namespace tfhe::circuit

#endif
