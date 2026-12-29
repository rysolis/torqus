// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_CONCEPT_BACKEND_HPP
#define TORQUS_CONCEPT_BACKEND_HPP

#include <concepts>
#include <cstddef>
#include <cstdint>

#include "torqus/structure/ciphertext/tlwe.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"

namespace torqus {

// An external product BlindRotate can run over a bootstrap key of n
// elements: bootstrap_key_type<n> is indexable, and exec_impl takes one of
// its elements as the TRGSW-side operand.
template <typename ExtProd, typename Rlwe, uint32_t n>
concept external_product_concept =
    requires { typename ExtProd::template bootstrap_key_type<n>; } &&
    requires(const typename ExtProd::template bootstrap_key_type<n>& bk,
             const TRLWE<typename Rlwe::torus_type, Rlwe::N>& trlwe,
             std::size_t i) {
      {
        ExtProd::exec_impl(bk[i], trlwe)
      } -> std::same_as<TRLWE<typename Rlwe::torus_type, Rlwe::N>>;
    };

// A bootstrap Backend gates and circuits run on. The Kst-templated
// exec_impl that also key-switches is needed only where the key switch is
// fused (FuseKeySwitch), so it isn't part of this concept.
template <typename Backend, typename Lwe, typename Rlwe>
concept gate_backend_concept =
    requires { typename Backend::bootstrap_key_type; } &&
    requires(const typename Rlwe::torus_type mu,
             const TRLWE<typename Rlwe::torus_type, Rlwe::N>& tv,
             const TLWE<typename Lwe::torus_type, Lwe::n>& tlwe,
             const typename Backend::bootstrap_key_type& bk) {
      {
        Backend::exec_impl(mu, tv, tlwe, bk)
      } -> std::same_as<TLWE<typename Rlwe::torus_type, Rlwe::N>>;
    };

// A bootstrap key Backend runs with: the key as generated
// (Backend::bootstrap_key_type) or one bootstrap_key::prepare made for
// another polynomial multiplication. Gates and circuits take any such key
// and run with the multiplication it is for.
template <typename Backend, typename Lwe, typename Rlwe, typename Key>
concept bootstrap_key_for = requires(
    const typename Rlwe::torus_type mu,
    const TRLWE<typename Rlwe::torus_type, Rlwe::N>& tv,
    const TLWE<typename Lwe::torus_type, Lwe::n>& tlwe, const Key& bk) {
  {
    Backend::exec_impl(mu, tv, tlwe, bk)
  } -> std::same_as<TLWE<typename Rlwe::torus_type, Rlwe::N>>;
};

}  // namespace torqus

#endif  // TORQUS_CONCEPT_BACKEND_HPP
