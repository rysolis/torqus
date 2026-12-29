// Copyright 2026, Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_UTILITY_TRACKER_IF_HPP
#define TFHE_UTILITY_TRACKER_IF_HPP

#include <cstdint>

#include "tfhe/utility/analysis/tracker/noise_tracker_interface.hpp"

// Noise amplitude K for max_i|X_i| over coefficient_count independent
// samples of standard deviation `stddev`, under the (unproven)
// simplification that each sample is exactly Gaussian rather than merely
// sigma-subgaussian -- see the README's Bootstrap Noise Bounds section.
// Informational only, never the basis for a pass/fail check (use
// NoiseTrackerInterface::confidence_threshold for the proven sub-Gaussian
// bound instead). `lambda` is the target security parameter: K is defined
// so that, under that Gaussian simplification, P(max_i|X_i| >= K) <=
// 2^-lambda, i.e. with probability 1 - 2^-lambda every one of the
// coefficient_count samples has |X_i| < K. Defined in variance_noise.hpp
// (needs boost::math, which production/wasm code must not pull in) --
// declaration only, so callers here can still name it.
double gaussian_amplitude_for_max_of(uint32_t coefficient_count, double lambda,
                                     double stddev);

inline NoiseTrackerInterface* get_noise_tracker_if();
inline NoiseTrackerInterface* get_key_noise_tracker_if();
inline NoiseTrackerInterface* get_variance_tracker_if();
inline NoiseTrackerInterface* get_key_variance_tracker_if();
inline void set_noise_tracker_if(NoiseTrackerInterface* impl);
inline void set_key_noise_tracker_if(NoiseTrackerInterface* impl);
inline void set_variance_tracker_if(NoiseTrackerInterface* impl);
inline void set_key_variance_tracker_if(NoiseTrackerInterface* impl);

#include "tfhe/utility/analysis/tracker/tracker_if_impl.hpp"

#endif