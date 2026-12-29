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

// A small, fast parameter set for tests that just need real (not trivial)
// logic to exercise quickly -- not tuned to any particular security level.
struct ToyParams {
  using Lwe = lwe_params<tlwe_core_params<ModTorus<16>, 4>>;
  using Rlwe = rlwe_params<trlwe_core_params<ModTorus<16>, 32>>;
  using Decomp = dcp_params<4, 6>;
  using Kst = kst_params<4, 6>;
};

}  // namespace torqus

#endif  // TORQUS_TEST_SUPPORT_PARAMS_HPP
