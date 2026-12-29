// Copyright 2026, Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TFHE_VARIANCE_NOISE_HPP
#define TFHE_VARIANCE_NOISE_HPP

#include <algorithm>
#include <bit>
#include <boost/math/distributions/normal.hpp>
#include <cmath>
#include <limits>
#include <numbers>

#include "tfhe/concept/tfhe.hpp"
#include "tfhe/gate.hpp"
#include "tfhe/operation.hpp"
#include "tfhe/params.hpp"
#include "tfhe/utility/analysis/tracker_if.hpp"

// Variance-based ("average-case") noise analysis, alongside noise.hpp's
// worst-case NoisePolicy. Every formula is the average-case
// corollary/lemma/theorem of Chillotti et al., "TFHE: Fast Fully
// Homomorphic Encryption over the Torus" (eprint.iacr.org/2018/421),
// specialized to k=1. As in the paper, a decomposition digit's variance is
// bounded by the square of its magnitude bound (beta^2 = (B/2)^2 for the
// gadget, (K/2)^2 for the balanced key-switch digits), so these are upper
// bounds on the variance under the Independence Heuristic (Assumption
// 3.11), not exact predictions.
//
// Tracker arguments carry variances (Var(Err(ct))); key variances are read
// from get_key_variance_tracker_if(). Encryptor/key generation/Tracked register
// both automatically under the Tracking feature.
template <typename Op>
struct VarianceNoisePolicy;

template <trlwe_concept Params>
struct VarianceNoisePolicy<tfhe::leveled::Add<Params>> {
  static constexpr uint32_t N = Params::N;

  template <typename Tracker, torus_concept Torus>
  static double compute(const Tracker* tracker, const TRLWE<Torus, N>& lhs,
                        const TRLWE<Torus, N>& rhs) {
    return tracker->get(lhs) + tracker->get(rhs);
  }
};

template <trlwe_concept Params>
struct VarianceNoisePolicy<tfhe::leveled::Sub<Params>> {
  static constexpr uint32_t N = Params::N;

  template <typename Tracker, torus_concept Torus>
  static double compute(const Tracker* tracker, const TRLWE<Torus, N>& lhs,
                        const TRLWE<Torus, N>& rhs) {
    return tracker->get(lhs) + tracker->get(rhs);
  }
};

namespace variance_noise_detail {

template <uint32_t B, uint32_t l>
constexpr double gadget_eps() {
  return std::ldexp(1.0, -static_cast<int>(std::bit_width(B - 1) * l + 1));
}

// Lemma 3.16's vartheta(C), k=1:
//   (k+1)*l*N*beta^2*Var(Err(C)) + (1+kN)*eps^2
template <uint32_t N, uint32_t B, uint32_t l>
double cmux_vartheta(double selector_variance) {
  double beta = static_cast<double>(B) / 2.0;
  double eps = gadget_eps<B, l>();
  return 2.0 * l * N * (beta * beta) * selector_variance +
         (1.0 + N) * eps * eps;
}

}  // namespace variance_noise_detail

// The bootstrap policies below cover the key as generated, multiplied
// with SchoolbookPolyMul, and any ExtProd swapped in that computes the
// exact product on that key. A key bootstrap_key::prepare made for another
// polynomial multiplication (or an ExtProd's own key) doesn't match
// compute()'s TRGSW/BootstrapKey parameters and isn't tracked, and the
// rounding error of an approximate (e.g. floating-point FFT) product isn't
// in these bounds.
//
// Corollary 3.14 (Average-case External Product), k=1:
//   Var(Err(A box b)) <= (k+1)*l*N*beta^2*Var(Err(A))
//                        + (1+kN)*||muA||_2^2*eps^2 + ||muA||_2^2*Var(Err(b))
// with ||muA||_2^2 <= 1 for a bit-message TRGSW.
template <typename Rlwe, typename Decomp>
  requires trlwe_concept<Rlwe> && decompose_concept<Decomp>
struct VarianceNoisePolicy<tfhe::bootstrap::ExternalProduct<Rlwe, Decomp>> {
  static constexpr uint32_t N = Rlwe::N;
  static constexpr uint32_t B = Decomp::B;
  static constexpr uint32_t l = Decomp::l;

  template <typename Tracker, torus_concept Torus>
  static double compute(const Tracker* tracker, const TRGSW<Torus, N, l>& lhs,
                        const TRLWE<Torus, N>& rhs) {
    return variance_noise_detail::cmux_vartheta<N, B, l>(tracker->get(lhs)) +
           tracker->get(rhs);
  }
};

// Lemma 3.16 (CMux gate), k=1:
//   Var(Err(CMux(C,d1,d0))) <= max(Var(Err(d0)),Var(Err(d1))) + vartheta(C)
template <typename Rlwe, typename Decomp,
          template <typename, typename> class ExtProd>
  requires trlwe_concept<Rlwe> && decompose_concept<Decomp>
struct VarianceNoisePolicy<tfhe::bootstrap::CMux<Rlwe, Decomp, ExtProd>> {
  static constexpr uint32_t N = Rlwe::N;
  static constexpr uint32_t B = Decomp::B;
  static constexpr uint32_t l = Decomp::l;

  template <typename Tracker, torus_concept Torus>
  static double compute(const Tracker* tracker,
                        const TRGSW<Torus, N, l>& selector,
                        const TRLWE<Torus, N>& lhs,
                        const TRLWE<Torus, N>& rhs) {
    return std::max(tracker->get(lhs), tracker->get(rhs)) +
           variance_noise_detail::cmux_vartheta<N, B, l>(
               tracker->get(selector));
  }
};

// Theorem 4.3 (BlindRotate), k=1, p=n CMux rounds, noiseless trivial test
// vector:
//   Var(Err(ACC)) <= n*(k+1)*l*N*beta^2*Var(Err(BK)) + n*(1+kN)*eps^2
template <typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename> class ExtProd>
  requires tlwe_concept<Lwe> && trlwe_concept<Rlwe> && decompose_concept<Decomp>
struct VarianceNoisePolicy<
    tfhe::bootstrap::BlindRotate<Lwe, Rlwe, Decomp, ExtProd>> {
  static constexpr uint32_t n = Lwe::n;
  using Torus = typename Rlwe::torus_type;
  static constexpr uint32_t N = Rlwe::N;
  static constexpr uint32_t M = 2 * N;
  static constexpr uint32_t B = Decomp::B;
  static constexpr uint32_t l = Decomp::l;

  static double from_key_variance(double bk_variance) {
    return static_cast<double>(n) *
           variance_noise_detail::cmux_vartheta<N, B, l>(bk_variance);
  }

  template <typename Tracker>
  static double compute(const Tracker*, const TRLWE<Torus, N>&,
                        const Vector<ModInt<M>, n + 1>&,
                        const BootstrapKey<Torus, N, l, n>& bk) {
    return from_key_variance(get_key_variance_tracker_if()->get(bk));
  }
};

// Theorem 6.2 (Bootstrapping TLWE-to-TLWE): BlindRotate's variance; the
// trailing SampleExtract and offset addition add none.
template <typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename> class ExtProd>
  requires tlwe_concept<Lwe> && trlwe_concept<Rlwe> && decompose_concept<Decomp>
struct VarianceNoisePolicy<
    tfhe::bootstrap::BasicGateBootstrap<Lwe, Rlwe, Decomp, ExtProd>> {
  using Torus = typename Lwe::torus_type;
  static constexpr uint32_t n = Lwe::n;
  using rTorus = typename Rlwe::torus_type;
  static constexpr uint32_t N = Rlwe::N;
  static constexpr uint32_t l = Decomp::l;

  static double from_key_variance(double bk_variance) {
    return VarianceNoisePolicy<tfhe::bootstrap::BlindRotate<
        Lwe, Rlwe, Decomp, ExtProd>>::from_key_variance(bk_variance);
  }

  template <typename Tracker>
  static double compute(const Tracker*, const rTorus, const TRLWE<rTorus, N>&,
                        const TLWE<Torus, n>&,
                        const BootstrapKey<rTorus, N, l, n>& bk) {
    return from_key_variance(get_key_variance_tracker_if()->get(bk));
  }
};

// Theorem 4.1 (Public Key Switching), average case, TLWE-to-TLWE (R=1,
// N_out=1):
//   Var(Err(c)) <= Var(Err(src)) + n*t*beta_KS^2*vartheta_KS + n*eps^2
// with balanced digits in [-K/2, K/2) (beta_KS = K/2; the paper's binary
// decomposition is the K=2 case) and eps = 1/(2*K^t). When DstTorus is
// narrower than SrcTorus, mod_switch rounds b() and each a()[i] to
// 2^-DstTorus::qbit, adding (n+1)*eps_ms^2 with eps_ms = 2^-(qbit+1)
// (proofs/lean/TorqusProofs/Leveled/KeySwitch.lean, keySwitch_modRound).
template <typename Src, typename Dst, typename Kst>
  requires tlwe_concept<Src> && tlwe_concept<Dst> && kst_concept<Kst>
struct VarianceNoisePolicy<tfhe::leveled::KeySwitch<Src, Dst, Kst>> {
  static constexpr uint32_t n = Dst::n;
  using SrcTorus = typename Src::torus_type;
  using DstTorus = typename Dst::torus_type;
  static constexpr uint32_t N = Src::n;
  static constexpr uint32_t K = Kst::K;
  static constexpr uint32_t t = Kst::t;

  static constexpr uint32_t Kbit = std::bit_width(K - 1);

  static double eps() {
    return std::ldexp(1.0, -static_cast<int>(Kbit * t + 1));
  }

  // mod_switch's rounding to DstTorus, 0 unless it narrows.
  static double mod_switch_variance() {
    if constexpr (DstTorus::qbit < SrcTorus::qbit) {
      double eps_ms = std::ldexp(1.0, -static_cast<int>(DstTorus::qbit + 1));
      return (N + 1.0) * eps_ms * eps_ms;
    } else {
      return 0.0;
    }
  }

  // The variance this KeySwitch adds on top of its input's.
  static double from_key_variance(double ksk_variance) {
    double beta = static_cast<double>(K) / 2.0;
    return N * t * (beta * beta) * ksk_variance + N * eps() * eps() +
           mod_switch_variance();
  }

  template <typename Tracker>
  static double compute(const Tracker* tracker, const TLWE<SrcTorus, N>& src,
                        const KeySwitchKey<DstTorus, n, t, N>& ksk) {
    return tracker->get(src) +
           from_key_variance(get_key_variance_tracker_if()->get(ksk[0][0]));
  }
};

// Variance GateBootstrap's own modulus switch to Z/2N adds to the phase it
// blind-rotates by (Section 6.1, Algorithm 9 line 2): each of the n+1
// coefficients is rounded to a multiple of 1/(2N), an error bounded by
// 1/(4N), so (paper convention, bound^2 per term) at most (n+1)/(4N)^2.
// Zero when Lwe's torus is already no finer than 1/(2N).
template <typename Lwe, typename Rlwe>
  requires tlwe_concept<Lwe> && trlwe_concept<Rlwe>
double modswitch_variance() {
  constexpr uint32_t log2_m = std::bit_width(2 * Rlwe::N - 1);
  if constexpr (Lwe::torus_type::qbit <= log2_m) {
    return 0.0;
  } else {
    double step = 1.0 / (4.0 * Rlwe::N);
    return (Lwe::n + 1.0) * step * step;
  }
}

// log2 of Pr[|X| >= margin] for X ~ Gaussian(0, variance): the probability
// that one phase with this variance decrypts on the wrong side of a
// decision boundary `margin` away. Stays finite far past where erfc
// underflows double, via erfc's asymptotic expansion.
inline double log2_failure_probability(double variance, double margin) {
  if (variance <= 0.0) {
    return -std::numeric_limits<double>::infinity();
  }
  double z = margin / std::sqrt(2.0 * variance);
  if (z < 20.0) {
    return std::log2(std::erfc(z));
  }
  // ln erfc(z) = -z^2 - ln(z*sqrt(pi)) + ln(1 - 1/(2z^2) + 3/(4z^4) - ...)
  double z2 = z * z;
  double ln_p = -z2 - std::log(z * std::sqrt(std::numbers::pi)) +
                std::log1p(-1.0 / (2.0 * z2) + 3.0 / (4.0 * z2 * z2));
  return ln_p / std::numbers::ln2;
}

// How a bootstrapped gate combines its two input ciphertexts before
// GateBootstrap, and how far from a decision boundary the combined phase
// sits. Inputs encode a bit as {0, 1/4}.
//   AND/OR/AND-NOT: c1 +- c2 +- 1/8 lands at an odd multiple of 1/8,
//                   1/8 from the boundaries at 0 and 1/2.
//   XOR:            2*(c1 + c2) lands at 0 or 1/2, 1/4 from the boundaries
//                   at +-1/4.
template <typename Gate>
struct GateNoiseShape;

template <typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename, typename> class Backend>
struct GateNoiseShape<tfhe::gate::HomAnd<Lwe, Rlwe, Decomp, Backend>> {
  static constexpr double lhs_coefficient_square = 1.0;
  static constexpr double rhs_coefficient_square = 1.0;
  static constexpr double margin = 1.0 / 8.0;
};

template <typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename, typename> class Backend>
struct GateNoiseShape<tfhe::gate::HomOr<Lwe, Rlwe, Decomp, Backend>>
    : GateNoiseShape<tfhe::gate::HomAnd<Lwe, Rlwe, Decomp, Backend>> {};

template <typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename, typename> class Backend>
struct GateNoiseShape<tfhe::gate::HomAndNot<Lwe, Rlwe, Decomp, Backend>>
    : GateNoiseShape<tfhe::gate::HomAnd<Lwe, Rlwe, Decomp, Backend>> {};

template <typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename, typename> class Backend>
struct GateNoiseShape<tfhe::gate::HomXor<Lwe, Rlwe, Decomp, Backend>> {
  static constexpr double lhs_coefficient_square = 4.0;
  static constexpr double rhs_coefficient_square = 4.0;
  static constexpr double margin = 1.0 / 4.0;
};

template <typename Gate>
struct gate_params;

template <template <typename, typename, typename,
                    template <typename, typename, typename> class> class G,
          typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename, typename> class Backend>
struct gate_params<G<Lwe, Rlwe, Decomp, Backend>> {
  using lwe = Lwe;
  using rlwe = Rlwe;
  using decomp = Decomp;
};

// Variance of the phase GateBootstrap actually rotates by when Gate runs
// on inputs of the given variances: the gate's linear combination plus the
// modulus switch to Z/2N. This, not the bootstrap's output variance, is
// what decides whether the gate decrypts correctly.
template <typename Gate>
double gate_bootstrap_input_variance(double lhs_variance, double rhs_variance) {
  using Shape = GateNoiseShape<Gate>;
  return Shape::lhs_coefficient_square * lhs_variance +
         Shape::rhs_coefficient_square * rhs_variance +
         modswitch_variance<typename gate_params<Gate>::lwe,
                            typename gate_params<Gate>::rlwe>();
}

template <typename Gate>
double gate_log2_failure_probability(double lhs_variance, double rhs_variance) {
  return log2_failure_probability(
      gate_bootstrap_input_variance<Gate>(lhs_variance, rhs_variance),
      GateNoiseShape<Gate>::margin);
}

// Same, reading both inputs' variances off the variance tracker.
template <typename Gate, typename Ciphertext>
double tracked_gate_log2_failure_probability(const Ciphertext& lhs,
                                             const Ciphertext& rhs) {
  const auto* tracker = get_variance_tracker_if();
  return gate_log2_failure_probability<Gate>(tracker->get(lhs),
                                             tracker->get(rhs));
}

// Variance of a gate's output after GateBootstrap and the KeySwitch back to
// Lwe, from the parameter sets alone: the bootstrap key is generated under
// Rlwe's alpha and the key-switch key under Lwe's (the destination
// SecretKey's), as SecretKey::generate_bootstrap_key/generate_key_switch_key
// do. Bootstrapping discards the input noise, so every gate output in a
// circuit has this variance regardless of depth.
template <typename Lwe, typename Rlwe, typename Decomp, typename Kst>
  requires tlwe_concept<Lwe> && trlwe_concept<Rlwe> &&
           decompose_concept<Decomp> && kst_concept<Kst>
double gate_output_variance() {
  double bk_variance = alpha_of<Rlwe>::value * alpha_of<Rlwe>::value;
  double ksk_variance = alpha_of<Lwe>::value * alpha_of<Lwe>::value;
  return VarianceNoisePolicy<tfhe::bootstrap::GateBootstrap<
             Lwe, Rlwe, Decomp>>::from_key_variance(bk_variance) +
         VarianceNoisePolicy<tfhe::leveled::KeySwitch<
             ExtractedLwe<Rlwe>, Lwe, Kst>>::from_key_variance(ksk_variance);
}

// log2 failure probability of Gate when both inputs are outputs of earlier
// gates (gate_output_variance), i.e. at any depth of a bootstrapped
// circuit. Compare against the target failure rate (e.g. -64 or -128).
template <typename Gate, typename Kst>
double steady_state_gate_log2_failure_probability() {
  using Lwe = typename gate_params<Gate>::lwe;
  using Rlwe = typename gate_params<Gate>::rlwe;
  using Decomp = typename gate_params<Gate>::decomp;
  double v = gate_output_variance<Lwe, Rlwe, Decomp, Kst>();
  return gate_log2_failure_probability<Gate>(v, v);
}

// Declared in tracker_if.hpp; defined here since it needs boost::math. The
// Bonferroni-adjusted multiplier reduces to the ordinary single-sample
// Gaussian z (~2.576) at coefficient_count=1, lambda=log2(100) (99%
// two-sided); K is that multiplier times `stddev`.
inline double gaussian_amplitude_for_max_of(uint32_t coefficient_count,
                                            double lambda, double stddev) {
  boost::math::normal_distribution<double> standard_normal(0.0, 1.0);
  double tail_probability =
      std::pow(2.0, -lambda) / (2.0 * static_cast<double>(coefficient_count));
  double multiplier = boost::math::quantile(
      boost::math::complement(standard_normal, tail_probability));
  return multiplier * stddev;
}

#endif  // TFHE_VARIANCE_NOISE_HPP
