// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_OPERATION_BOOTSTRAP_PRIMITIVES_EXTERNAL_PRODUCT_HPP
#define TORQUS_OPERATION_BOOTSTRAP_PRIMITIVES_EXTERNAL_PRODUCT_HPP

#include <concepts>
#include <cstddef>
#include <cstdint>

#include "torqus/primitive/concept/torus.hpp"

#include "torqus/algebra/poly_mul.hpp"

#include "torqus/concept/tfhe.hpp"
#include "torqus/structure/ciphertext/trgsw.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"
#include "torqus/structure/gadget/gadget_repr.hpp"
#include "torqus/structure/key/bootstrap_key.hpp"

namespace torqus::bootstrap {

// Sums the 4l products of the decomposed TRLWE and the TRGSW, multiplying
// with the polynomial multiplication the TRGSW is for (its PolyMul, see
// TRGSW and bootstrap_key::prepare), through poly_mul_traits (see
// torqus/algebra/poly_mul.hpp): each digit is transformed once and used for
// both output polynomials, products accumulate in the transformed domain, and
// only the two sums are transformed back. With SchoolbookPolyMul nothing is
// transformed.
template <typename Rlwe, typename Decomp>
  requires trlwe_concept<Rlwe> && decompose_concept<Decomp>
class ExternalProduct {
 public:
  using Torus = typename Rlwe::torus_type;
  static constexpr uint32_t N = Rlwe::N;
  static constexpr uint32_t B = Decomp::B;
  static constexpr uint32_t l = Decomp::l;

  // The bootstrap key as generated. A key bootstrap_key::prepare made for
  // another PolyMul is taken as well.
  template <uint32_t n>
  using bootstrap_key_type = BootstrapKey<Torus, N, l, n>;

  // trlwe is a TRLWE or a TrlweExpr evaluating to one; it is read once,
  // before anything is written.
  template <typename PolyMul, typename In>
    requires poly_mul_concept<PolyMul, Torus, N> &&
             std::constructible_from<GadgetTRLWE<Rlwe, Decomp>, const In&>
  static TRLWE<Torus, N> exec_impl(const TRGSW<Torus, N, l, PolyMul>& trgsw,
                                   const In& trlwe) {
    using traits = poly_mul_traits<PolyMul>;
    // Each sum adds 2l products; the digits are balanced, in [-B/2, B/2).
    static_assert(
        traits::template can_accumulate<Torus, N, std::size_t{2} * l, B / 2>,
        "PolyMul cannot sum the external product's products for these "
        "parameters (see poly_mul_traits::can_accumulate)");
    GadgetTRLWE<Rlwe, Decomp> gadget(trlwe);

    typename traits::template accumulator_type<Torus, N> acc_a{};
    typename traits::template accumulator_type<Torus, N> acc_b{};
    for (size_t i = 0; i < l; ++i) {
      decltype(auto) digit_a = traits::forward(gadget.a()[i]);
      decltype(auto) digit_b = traits::forward(gadget.b()[i]);
      acc_a += traits::multiply(digit_a, trgsw[i].a());
      acc_a += traits::multiply(digit_b, trgsw[l + i].a());
      acc_b += traits::multiply(digit_a, trgsw[i].b());
      acc_b += traits::multiply(digit_b, trgsw[l + i].b());
    }
    return TRLWE<Torus, N>(traits::inverse(acc_a), traits::inverse(acc_b));
  }
};

}  // namespace torqus::bootstrap

#endif  // TORQUS_OPERATION_BOOTSTRAP_PRIMITIVES_EXTERNAL_PRODUCT_HPP