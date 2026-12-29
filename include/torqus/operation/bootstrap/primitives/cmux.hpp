// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_OPERATION_BOOTSTRAP_PRIMITIVES_CMUX_HPP
#define TORQUS_OPERATION_BOOTSTRAP_PRIMITIVES_CMUX_HPP

#include "torqus/primitive/concept/torus.hpp"

#include "torqus/algebra/poly.hpp"

#include "torqus/concept/tfhe.hpp"
#include "torqus/operation/bootstrap/primitives/external_product.hpp"
#include "torqus/operation/leveled/add.hpp"
#include "torqus/operation/leveled/sub.hpp"
#include "torqus/structure/ciphertext/trgsw.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"

namespace torqus::bootstrap {

// ExtProd is the external product used for the selection; bk is whatever
// key element its exec_impl takes.
template <typename Rlwe, typename Decomp,
          template <typename, typename> class ExtProd = ExternalProduct>
  requires trlwe_concept<Rlwe> && decompose_concept<Decomp>
class CMux {
 public:
  static constexpr uint32_t N = Rlwe::N;
  static constexpr uint32_t l = Decomp::l;

  template <torus_concept Torus, typename Trgsw>
    requires requires(const Trgsw& bk, const TRLWE<Torus, N>& trlwe) {
      ExtProd<Rlwe, Decomp>::exec_impl(bk, trlwe);
    }
  static TRLWE<Torus, N> exec_impl(const Trgsw& bk,
                                   const TRLWE<Torus, N>& cand0,
                                   const TRLWE<Torus, N>& cand1) {
    return leveled::Add<Rlwe>::exec_impl(
        ExtProd<Rlwe, Decomp>::exec_impl(
            bk, leveled::Sub<Rlwe>::exec_impl(cand1, cand0)),
        cand0);
  }
};

}  // namespace torqus::bootstrap

#endif  // TORQUS_OPERATION_BOOTSTRAP_PRIMITIVES_CMUX_HPP