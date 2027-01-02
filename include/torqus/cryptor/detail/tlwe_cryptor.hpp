// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_CRYPTOR_DETAIL_TLWE_CRYPTOR_HPP
#define TORQUS_CRYPTOR_DETAIL_TLWE_CRYPTOR_HPP

#include <random>

#include "torqus/primitive/concept/torus.hpp"
#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/utility/randomize.hpp"
#include "torqus/algebra/vector.hpp"

#include "torqus/concept/tfhe.hpp"
#include "torqus/params.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"

namespace torqus::tlwe {

template <tlwe_concept Params, torus_concept Torus, typename Engine>
TLWE<Torus, Params::n> encrypt(
    const std::shared_ptr<const UInt::raw_value_type[]>& secret, Engine& eng,
    const Torus& message) {
  static_assert(noise_concept<Params>,
                "Params sets no noise: mix noise_params into lwe_params / "
                "rlwe_params (torqus/params.hpp)");
  TLWE<Torus, Params::n> ct;
  randomize(ct.a(), eng.get());
  for (uint32_t i = 0; i < ct.dimension(); ++i) {
    ct.b() += uint_for_t<Torus>(secret[i]) * static_cast<Torus>(ct.a()[i]);
  }
  ct.b() += message;
  ct.b() += gaussian_noise<Torus>(eng.get(), alpha_of<Params>::value);
  return ct;
}

template <tlwe_concept Params, torus_concept Torus>
Torus decrypt(const std::shared_ptr<const UInt::raw_value_type[]>& secret,
              const TLWE<Torus, Params::n>& ct) {
  Torus pt = ct.b();
  for (uint32_t i = 0; i < ct.dimension(); ++i) {
    pt -= uint_for_t<Torus>(secret[i]) * static_cast<Torus>(ct.a()[i]);
  }
  return pt;
}

}  // namespace torqus::tlwe

#endif  // TORQUS_CRYPTOR_DETAIL_TLWE_CRYPTOR_HPP