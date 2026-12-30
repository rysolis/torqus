#include "torqus/utility/analysis/variance_noise.hpp"
#include <gtest/gtest.h>

#include <cmath>
#include <iostream>

#include "torqus/gate.hpp"
#include "torqus/params.hpp"
#include "torqus/structure/key/public_key.hpp"

#include "support/params.hpp"

using namespace torqus;

TEST(KeySwitchVarianceTest, AddsModSwitchRoundingWhenNarrowing) {
  // From ModTorus<32> to ModTorus<16>, mod_switch rounds b() and the srcN
  // a()[i] to 2^-16 each: the variance gains (srcN + 1) * (2^-17)^2.
  constexpr uint32_t srcN = 5, dstN = 3;
  using Kst = kst_params<4, 2>;
  using Dst = tlwe_core_params<ModTorus<16>, dstN>;
  using Same = VarianceNoisePolicy<torqus::leveled::KeySwitch<
      tlwe_core_params<ModTorus<16>, srcN>, Dst, Kst>>;
  using Narrow = VarianceNoisePolicy<torqus::leveled::KeySwitch<
      tlwe_core_params<ModTorus<32>, srcN>, Dst, Kst>>;

  EXPECT_EQ(Same::mod_switch_variance(), 0.0);
  EXPECT_DOUBLE_EQ(Narrow::mod_switch_variance(),
                   (srcN + 1) * std::ldexp(1.0, -34));
  EXPECT_DOUBLE_EQ(
      Narrow::from_key_variance(0.25) - Same::from_key_variance(0.25),
      (srcN + 1) * std::ldexp(1.0, -34));
}

TEST(Log2FailureProbabilityTest, MatchesErfcAtOneSigma) {
  // Pr[|X| >= sigma] = erfc(1/sqrt(2)) ~= 0.3173.
  EXPECT_NEAR(log2_failure_probability(1.0, 1.0),
              std::log2(std::erfc(1.0 / std::sqrt(2.0))), 1e-12);
}

TEST(Log2FailureProbabilityTest, ContinuousAcrossAsymptoticSwitch) {
  // The switch to erfc's asymptotic expansion happens at z = 20.
  double margin = 20.0 * std::sqrt(2.0);
  double below = log2_failure_probability(1.0, margin * (1.0 - 1e-6));
  double above = log2_failure_probability(1.0, margin * (1.0 + 1e-6));
  EXPECT_NEAR(below, above, 1e-2);
}

TEST(Log2FailureProbabilityTest, StaysFiniteWhereErfcUnderflows) {
  // z = 40: erfc(40) underflows double, ln erfc(40) ~= -1600 - ln(40 sqrt(pi)).
  double p = log2_failure_probability(1.0, 40.0 * std::sqrt(2.0));
  EXPECT_TRUE(std::isfinite(p));
  EXPECT_NEAR(p, (-1600.0 - std::log(40.0 * std::sqrt(M_PI))) / std::log(2.0),
              1e-3);
}

TEST(Log2FailureProbabilityTest, NoiselessNeverFails) {
  EXPECT_EQ(log2_failure_probability(0.0, 0.125),
            -std::numeric_limits<double>::infinity());
}

TEST(GateFailureProbabilityTest, XorUsesItsDoubledCoefficientsAndMargin) {
  using P = ProductionParams;
  using And = torqus::gate::HomAnd<P::Lwe, P::Rlwe, P::Decomp>;
  using Xor = torqus::gate::HomXor<P::Lwe, P::Rlwe, P::Decomp>;
  double v = 1e-4;
  double ms = modswitch_variance<P::Lwe, P::Rlwe>();
  EXPECT_DOUBLE_EQ(gate_bootstrap_input_variance<And>(v, v), 2.0 * v + ms);
  EXPECT_DOUBLE_EQ(gate_bootstrap_input_variance<Xor>(v, v), 8.0 * v + ms);
  EXPECT_DOUBLE_EQ(gate_log2_failure_probability<Xor>(v, v),
                   log2_failure_probability(8.0 * v + ms, 0.25));
}

TEST(GateFailureProbabilityTest, ReportsProductionParams) {
  using P = ProductionParams;
  using And = torqus::gate::HomAnd<P::Lwe, P::Rlwe, P::Decomp>;
  using Xor = torqus::gate::HomXor<P::Lwe, P::Rlwe, P::Decomp>;

  double out = gate_output_variance<P::Lwe, P::Rlwe, P::Decomp, P::Kst>();
  double and_p = steady_state_gate_log2_failure_probability<And, P::Kst>();
  double xor_p = steady_state_gate_log2_failure_probability<Xor, P::Kst>();

  std::cout << "gate output stddev     : " << std::sqrt(out) << '\n'
            << "modswitch stddev       : "
            << std::sqrt(modswitch_variance<P::Lwe, P::Rlwe>()) << '\n'
            << "AND log2 failure prob. : " << and_p << '\n'
            << "XOR log2 failure prob. : " << xor_p << '\n';

  EXPECT_TRUE(std::isfinite(and_p));
  EXPECT_TRUE(std::isfinite(xor_p));
  EXPECT_LT(and_p, -64.0);
  EXPECT_LT(xor_p, -64.0);
}

// A gate whose inputs were encrypted under a PublicKey of
// min_public_key_samples samples, on the README's parameters.
TEST(GateFailureProbabilityTest, ReportsPublicKeyInputsAtProductionParams) {
  using P = ProductionParams;
  using And = torqus::gate::HomAnd<P::Lwe, P::Rlwe, P::Decomp>;
  using Xor = torqus::gate::HomXor<P::Lwe, P::Rlwe, P::Decomp>;
  constexpr uint32_t m =
      min_public_key_samples<typename P::Lwe::torus_type, P::Lwe::n>;

  double alpha = alpha_of<P::Lwe>::value;
  double v = public_key_encryption_variance<m>(alpha * alpha);
  EXPECT_DOUBLE_EQ(v, m / 2.0 * alpha * alpha);

  double and_p = gate_log2_failure_probability<And>(v, v);
  double xor_p = gate_log2_failure_probability<Xor>(v, v);

  std::cout << "public-key samples     : " << m << '\n'
            << "public-key stddev      : " << std::sqrt(v) << '\n'
            << "AND log2 failure prob. : " << and_p << '\n'
            << "XOR log2 failure prob. : " << xor_p << '\n';

  EXPECT_LT(and_p, -64.0);
  EXPECT_LT(xor_p, -64.0);
}
