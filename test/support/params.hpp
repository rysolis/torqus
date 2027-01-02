// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_TEST_SUPPORT_PARAMS_HPP
#define TORQUS_TEST_SUPPORT_PARAMS_HPP

#include "torqus/primitive/torus.hpp"

#include "torqus/params.hpp"

namespace torqus {

// The README's parameter set: estimated at about 132 bits (Lwe) and 131.5
// bits (Rlwe) by lattice-estimator, with an AND gate failure probability of
// about 2^-78.
struct ProductionParams {
  using Lwe = lwe_params<tlwe_core_params<ModTorus<32>, 750>, noise_params<16>>;
  using Rlwe =
      rlwe_params<trlwe_core_params<ModTorus<32>, 1024>, noise_params<23>>;
  using Decomp = dcp_params<32, 4>;
  using Kst = kst_params<8, 4>;
};

// Encrypts with no noise, asked for by name where a test checks exact values.
// Mix it into lwe_params / rlwe_params in place of noise_params: encryption
// rejects params that set no noise at all.
struct zero_noise {
  static constexpr double alpha = 0.0;
};

// A small, fast parameter set for tests that just need real (not trivial)
// logic to exercise quickly -- not tuned to any particular security level.
// It encrypts without noise (zero_noise).
struct ToyParams {
  using Lwe = lwe_params<tlwe_core_params<ModTorus<16>, 4>, zero_noise>;
  using Rlwe = rlwe_params<trlwe_core_params<ModTorus<16>, 32>, zero_noise>;
  using Decomp = dcp_params<4, 6>;
  using Kst = kst_params<4, 6>;
};

}  // namespace torqus

#endif  // TORQUS_TEST_SUPPORT_PARAMS_HPP
