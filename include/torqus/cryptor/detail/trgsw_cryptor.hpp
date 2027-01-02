// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_CRYPTOR_DETAIL_TRGSW_CRYPTOR_HPP
#define TORQUS_CRYPTOR_DETAIL_TRGSW_CRYPTOR_HPP

#include <cstddef>
#include <cstdint>
#include <memory>

#include "torqus/primitive/concept/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly.hpp"

#include "torqus/concept/tfhe.hpp"
#include "torqus/cryptor/detail/trlwe_cryptor.hpp"
#include "torqus/params.hpp"
#include "torqus/structure/ciphertext/trgsw.hpp"

namespace torqus::trgsw {

// The rows are TRLWEs of 0, row j and row l + j encrypted in turn, to which
// pt[0] times the gadget matrix is added.
template <typename Params, typename Engine>
  requires trlwe_concept<Params> && decompose_concept<Params>
TRGSW<typename Params::torus_type, Params::N, Params::l> encrypt(
    const std::shared_ptr<const UInt::raw_value_type[]>& secret, Engine& eng,
    const Poly<uint_for_t<typename Params::torus_type>, Params::N>& pt) {
  using Torus = typename Params::torus_type;
  constexpr uint32_t N = Params::N;
  constexpr uint32_t l = Params::l;

  TRGSW<Torus, N, l> ct;
  for (size_t j = 0; j < l; ++j) {
    ct[j] = trlwe::encrypt<Params>(secret, eng, Poly<Torus, N>());
    ct[l + j] = trlwe::encrypt<Params>(secret, eng, Poly<Torus, N>());
  }
  ct += static_cast<typename Torus::raw_value_type>(pt[0]) *
        gadget::matrix<Params::B>;
  return ct;
}

}  // namespace torqus::trgsw

#endif  // TORQUS_CRYPTOR_DETAIL_TRGSW_CRYPTOR_HPP