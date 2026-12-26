// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_BLINDROTATE_HPP
#define TFHE_BLINDROTATE_HPP

#include <cmath>

#include "primitive/modint.hpp"

#include "algebra/rotate.hpp"
#include "algebra/vector.hpp"

#include "tfhe/concept/backend.hpp"
#include "tfhe/concept/tfhe.hpp"
#include "tfhe/math/modswitch.hpp"
#include "tfhe/operation/bootstrap/primitives/cmux.hpp"
#include "tfhe/structure/ciphertext/trgsw.hpp"
#include "tfhe/structure/ciphertext/trlwe.hpp"
#include "tfhe/structure/key/bootstrap_key.hpp"

namespace tfhe::bootstrap {

template <typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename> class ExtProd = ExternalProduct>
  requires tlwe_concept<Lwe> && trlwe_concept<Rlwe> &&
           decompose_concept<Decomp> &&
           external_product_concept<ExtProd<Rlwe, Decomp>, Rlwe, Lwe::n>
class BlindRotate {
  static constexpr uint32_t n = Lwe::n;

  using Torus = typename Rlwe::torus_type;
  static constexpr uint32_t N = Rlwe::N;
  static constexpr uint32_t M = 2 * N;

  static constexpr uint32_t l = Decomp::l;

 public:
  using bootstrap_key_type =
      typename ExtProd<Rlwe, Decomp>::template bootstrap_key_type<n>;

  // Key is bootstrap_key_type, or any key whose TRGSWs ExtProd takes (e.g.
  // one bootstrap_key::prepare made for another polynomial multiplication).
  template <typename Key>
    requires requires(const Key& bk, const TRLWE<Torus, N>& trlwe) {
      ExtProd<Rlwe, Decomp>::exec_impl(bk[0], trlwe);
    }
  static TRLWE<Torus, N> exec_impl(const TRLWE<Torus, N>& tv,
                                   const Vector<ModInt<M>, n + 1>& amount,
                                   const Key& bk) {
    // Negated in ModInt<M>, so neg_b is below M and fits rotate()'s uint32_t.
    ModInt<M> b = amount[n];
    uint32_t neg_b = static_cast<uint32_t>((-b).value());
    TRLWE<Torus, N> acc = rotate(tv, neg_b);

    for (size_t i = 0; i < n; ++i) {
      ModInt<M> ai = amount[i];
      uint32_t ai_amount = static_cast<uint32_t>(ai.value());
      acc = CMux<Rlwe, Decomp, ExtProd>::exec_impl(
          bk[i], acc, TRLWE<Torus, N>(rotate(acc, ai_amount)));
    }
    return acc;
  }
};

}  // namespace tfhe::bootstrap

#endif  // TFHE_BLINDROTATE_HPP