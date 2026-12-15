// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_EXTERNAL_PRODUCT_HPP
#define TFHE_EXTERNAL_PRODUCT_HPP

#include "primitive/concept/torus.hpp"

#include "algebra/poly_mul.hpp"

#include "tfhe/concept/tfhe.hpp"
#include "tfhe/structure/ciphertext/trgsw.hpp"
#include "tfhe/structure/ciphertext/trlwe.hpp"
#include "tfhe/structure/gadget/gadget_repr.hpp"
#include "tfhe/structure/key/bootstrap_key.hpp"

namespace tfhe::bootstrap {

// PolyMul (see algebra/poly_mul.hpp) runs each of the 4l polynomial
// multiplications on its own, so a transform-based PolyMul pays a forward and
// inverse transform per multiplication. To accumulate in the transform domain
// instead, replace the whole external product (see BasicGateBootstrap's
// ExtProd).
//
// BasicGateBootstrap takes an external product with exactly <Rlwe, Decomp>,
// so pass a variant through an alias template:
//   template <typename R, typename D>
//   using NttMulExternalProduct = BasicExternalProduct<R, D, NttPolyMul>;
template <typename Rlwe, typename Decomp, typename PolyMul>
  requires trlwe_concept<Rlwe> && decompose_concept<Decomp> &&
           poly_mul_concept<PolyMul, typename Rlwe::torus_type, Rlwe::N>
class BasicExternalProduct {
 public:
  static constexpr uint32_t N = Rlwe::N;

  static constexpr uint32_t B = Decomp::B;
  static constexpr uint32_t l = Decomp::l;

  // The bootstrap key BlindRotate hands this class one TRGSW of at a time.
  // A replacement (e.g. NTT-based) external product names its own,
  // pre-transformed key type here instead.
  template <uint32_t n>
  using bootstrap_key_type = BootstrapKey<typename Rlwe::torus_type, N, l, n>;

  template <torus_concept Torus>
  static TRLWE<Torus, N> exec_impl(const TRGSW<Torus, N, l>& trgsw,
                                   const TRLWE<Torus, N>& trlwe) {
    GadgetTRLWE<Rlwe, Decomp> gadget(trlwe);
    TRLWE<Torus, N> res;
    for (size_t i = 0; i < Decomp::l; ++i) {
      res.a() += PolyMul::multiply(gadget.a()[i], trgsw[i].a());
      res.a() += PolyMul::multiply(gadget.b()[i], trgsw[l + i].a());
      res.b() += PolyMul::multiply(gadget.a()[i], trgsw[i].b());
      res.b() += PolyMul::multiply(gadget.b()[i], trgsw[l + i].b());
    }
    return res;
  }
};

template <typename Rlwe, typename Decomp>
using ExternalProduct = BasicExternalProduct<Rlwe, Decomp, SchoolbookPolyMul>;

}  // namespace tfhe::bootstrap

#endif  // TFHE_EXTERNAL_PRODUCT_HPP