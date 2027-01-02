// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_CRYPTOR_DETAIL_TRLWE_CRYPTOR_HPP
#define TORQUS_CRYPTOR_DETAIL_TRLWE_CRYPTOR_HPP

#include <functional>
#include <memory>
#include <random>

#include "torqus/primitive/concept/torus.hpp"
#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly_mul.hpp"
#include "torqus/algebra/utility/randomize.hpp"
#include "torqus/algebra/vector.hpp"

#include "torqus/concept/tfhe.hpp"
#include "torqus/params.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"
#include "torqus/structure/ciphertext/trgsw.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"

namespace torqus::trlwe {

template <trlwe_concept Params, torus_concept Torus, typename Engine>
TRLWE<Torus, Params::N> encrypt(
    const std::shared_ptr<const UInt::raw_value_type[]>& secret, Engine& eng,
    const Poly<Torus, Params::N>& pt) {
  constexpr uint32_t N = Params::N;
  static_assert(noise_concept<Params>,
                "Params sets no noise: mix noise_params into lwe_params / "
                "rlwe_params (torqus/params.hpp)");

  TRLWE<Torus, N> ct;
  randomize(ct.a(), eng.get());
  Poly<uint_for_t<Torus>, N> secret_poly(secret.get(), secret.get() + N);
  ct.b() = pt + SchoolbookPolyMul::multiply(secret_poly, ct.a());
  for (uint32_t i = 0; i < N; ++i) {
    ct.b()[i] = static_cast<Torus>(ct.b()[i]) +
                gaussian_noise<Torus>(eng.get(), alpha_of<Params>::value);
  }
  return ct;
}

template <trlwe_concept Params, torus_concept Torus>
Poly<Torus, Params::N> decrypt(
    const std::shared_ptr<const UInt::raw_value_type[]>& secret,
    const TRLWE<Torus, Params::N>& ct) {
  constexpr uint32_t N = Params::N;

  Poly<uint_for_t<Torus>, N> secret_poly(secret.get(), secret.get() + N);
  return ct.b() - SchoolbookPolyMul::multiply(secret_poly, ct.a());
}

template <trlwe_concept Params, torus_concept Torus>
Torus decrypt(const std::shared_ptr<const UInt::raw_value_type[]>& secret,
              const TLWE<Torus, Params::N>& ct) {
  Torus pt = ct.b();
  for (uint32_t i = 0; i < ct.dimension(); ++i) {
    pt -= uint_for_t<Torus>(secret[i]) * static_cast<Torus>(ct.a()[i]);
  }
  return pt;
}

}  // namespace torqus::trlwe

#endif  // TORQUS_CRYPTOR_DETAIL_TRLWE_CRYPTOR_HPP