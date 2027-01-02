// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_EVALUATOR_HPP
#define TORQUS_EVALUATOR_HPP

#include <array>
#include <cstdint>
#include <memory>
#include <stdexcept>
#include <utility>
#include <vector>

#include "torqus/cipher/cipher.hpp"
#include "torqus/circuit/binary_expansion.hpp"
#include "torqus/circuit/reslot.hpp"
#include "torqus/concept/backend.hpp"
#include "torqus/gate/hom_and.hpp"
#include "torqus/gate/hom_and_not.hpp"
#include "torqus/gate/hom_or.hpp"
#include "torqus/gate/hom_xor.hpp"
#include "torqus/operation/bootstrap/gate_bootstrap.hpp"
#include "torqus/structure/key/eval_key.hpp"

namespace torqus {

// Evaluator holds an EvalKey and runs the gates and circuits with it, so a
// caller passes only ciphertexts:
//
//   Evaluator evaluator(std::move(eval_key));
//   Cipher<Lwe> ab = evaluator.hom_and(a, b);
//   auto onehot = evaluator.binary_expansion<4>(bits);
//
// The EvalKey is shared, not copied: several Evaluators (e.g. one per
// thread) can hold the same one through a shared_ptr, and it lives as long
// as any of them does. set_eval_key swaps it for another; it is not safe to
// call while another thread runs this Evaluator.
//
// Backend is the bootstrap the gates and circuits run (see HomAnd's own doc
// comment, torqus/gate/hom_and.hpp), and Key is the EvalKey's bootstrap key
// type: Backend's bootstrap_key_type, or a key eval_key::prepare made for
// another polynomial multiplication.
template <typename Lwe, typename Rlwe, typename Decomp, typename Kst,
          template <typename, typename, typename> class Backend =
              torqus::bootstrap::GateBootstrap,
          typename Key =
              typename Backend<Lwe, Rlwe, Decomp>::bootstrap_key_type>
  requires bootstrap_key_for<Backend<Lwe, Rlwe, Decomp>, Lwe, Rlwe, Key>
class Evaluator {
 public:
  using eval_key_type = EvalKey<Lwe, Rlwe, Decomp, Kst, Key>;
  using ciphertext_type = Cipher<Lwe>;

  explicit Evaluator(eval_key_type evk)
      : evk_(std::make_shared<const eval_key_type>(std::move(evk))) {}

  explicit Evaluator(std::shared_ptr<const eval_key_type> evk)
      : evk_(checked(std::move(evk))) {}

  void set_eval_key(eval_key_type evk) {
    evk_ = std::make_shared<const eval_key_type>(std::move(evk));
  }

  void set_eval_key(std::shared_ptr<const eval_key_type> evk) {
    evk_ = checked(std::move(evk));
  }

  const eval_key_type& eval_key() const noexcept { return *evk_; }

  Cipher<Lwe> hom_and(const Cipher<Lwe>& c1, const Cipher<Lwe>& c2) const {
    return torqus::gate::HomAnd<Lwe, Rlwe, Decomp, Backend>::exec(c1, c2,
                                                                  *evk_);
  }

  Cipher<Lwe> hom_and_not(const Cipher<Lwe>& c1, const Cipher<Lwe>& c2) const {
    return torqus::gate::HomAndNot<Lwe, Rlwe, Decomp, Backend>::exec(c1, c2,
                                                                     *evk_);
  }

  Cipher<Lwe> hom_or(const Cipher<Lwe>& c1, const Cipher<Lwe>& c2) const {
    return torqus::gate::HomOr<Lwe, Rlwe, Decomp, Backend>::exec(c1, c2, *evk_);
  }

  Cipher<Lwe> hom_xor(const Cipher<Lwe>& c1, const Cipher<Lwe>& c2) const {
    return torqus::gate::HomXor<Lwe, Rlwe, Decomp, Backend>::exec(c1, c2,
                                                                  *evk_);
  }

  // The one-hot expansion of ceil(log2(H)) bit-ciphertexts. bits[0] is the
  // ones bit of the slot number: for H = 4 and bits = {b0, b1}, slot
  // b0 + 2 * b1 is true and every other slot false. Throws
  // std::invalid_argument unless bits has exactly ceil(log2(H)) elements
  // (see torqus/circuit/binary_expansion.hpp).
  template <uint32_t H>
  std::array<Cipher<Lwe>, H> binary_expansion(
      const std::vector<Cipher<Lwe>>& bits) const {
    return torqus::circuit::BinaryExpansion<H, Lwe, Rlwe, Decomp, Kst,
                                            Backend>::exec(bits, *evk_);
  }

  // ct moved from a Dial<InResolution> onto a Dial<OutResolution> (see
  // torqus/circuit/reslot.hpp).
  template <uint32_t InResolution, uint32_t OutResolution>
  Cipher<Lwe> reslot(const Cipher<Lwe>& ct) const {
    return torqus::circuit::Reslot<InResolution, OutResolution, Lwe, Rlwe,
                                   Decomp, Kst, Backend>::exec(ct, *evk_);
  }

 private:
  static std::shared_ptr<const eval_key_type> checked(
      std::shared_ptr<const eval_key_type> evk) {
    if (!evk) {
      throw std::invalid_argument("Evaluator: null EvalKey");
    }
    return evk;
  }

  std::shared_ptr<const eval_key_type> evk_;
};

template <typename Lwe, typename Rlwe, typename Decomp, typename Kst,
          typename Key>
Evaluator(EvalKey<Lwe, Rlwe, Decomp, Kst, Key>)
    -> Evaluator<Lwe, Rlwe, Decomp, Kst, torqus::bootstrap::GateBootstrap, Key>;

template <typename Lwe, typename Rlwe, typename Decomp, typename Kst,
          typename Key>
Evaluator(std::shared_ptr<const EvalKey<Lwe, Rlwe, Decomp, Kst, Key>>)
    -> Evaluator<Lwe, Rlwe, Decomp, Kst, torqus::bootstrap::GateBootstrap, Key>;

}  // namespace torqus

#endif  // TORQUS_EVALUATOR_HPP
