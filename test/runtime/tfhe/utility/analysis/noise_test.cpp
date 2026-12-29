// "Formula" tests for torqus/utility/analysis/noise.hpp: each
// NoisePolicy<Op>::compute() is called directly, with hand-picked bounds
// instead of ones observed from a real encrypt/exec/decrypt run. Each test
// computes its expected value from the same named coefficients (B, l, N, n, t,
// K, eps, ...) noise.hpp's own NOTE comments describe -- via a plain double
// expression written independently of noise.hpp's ExactBound machinery --
// rather than a pre-collapsed decimal, so the test still fails if a coefficient
// in noise.hpp drifts from that spec. Every input is chosen so the whole
// computation stays an exact binary fraction, so ExpectedBound's one-ulp nudge
// (see below) is the only rounding in play and EXPECT_DOUBLE_EQ is exact.
//
// This only confirms compute() implements its intended formula correctly
// (right coefficients, right operand, max vs sum, ...). It says nothing
// about whether that formula actually bounds a real ciphertext's error --
// that is a separate, statistical question left to each Op's own runtime
// test (e.g. key_switch_test.cpp's EXPECT_LE(norm, tracker->get(...))).

#include "torqus/utility/analysis/noise.hpp"
#include <gtest/gtest.h>

#include <bit>
#include <cmath>
#include <limits>

#include "torqus/params.hpp"

using namespace torqus;

namespace noise_test {

// to_round_up() (exact_bound.hpp) always nudges its result one ulp past the
// exact rational value, even when that value is already an exactly
// representable double -- so the expected value for an exact-binary-fraction
// hand computation is one nextafter() past it, not the value itself.
double ExpectedBound(double exact_value) {
  return std::nextafter(exact_value, std::numeric_limits<double>::infinity());
}

// eps() as every NoisePolicy specialization defines it:
// 2^-(digit_bits*rounds+1), where digit_bits is the decomposition base's bit
// width. Reimplemented here with plain double arithmetic, independently of
// noise.hpp's ExactBound-based eps(), so a mistake in that eps() (wrong
// exponent, wrong digit-bit count) still shows up as a mismatch.
double Eps(uint32_t digit_bits, uint32_t rounds) {
  return std::ldexp(1.0, -static_cast<int>(digit_bits * rounds + 1));
}

}  // namespace noise_test

using noise_test::Eps;
using noise_test::ExpectedBound;

TEST(NoiseFormulaTest, AddSumsBothInputBounds) {
  using Torus = ModTorus<16>;
  using Rlwe = trlwe_core_params<Torus, 4>;

  const double e_lhs = 0.5;
  const double e_rhs = 0.25;

  double bound = NoisePolicy<torqus::leveled::Add<Rlwe>>::compute(e_lhs, e_rhs);
  EXPECT_DOUBLE_EQ(bound, ExpectedBound(e_lhs + e_rhs));
}

TEST(NoiseFormulaTest, SubSumsBothInputBounds) {
  // |e1 - e2| <= |e1| + |e2|: Sub's bound is a sum too, not a difference.
  using Torus = ModTorus<16>;
  using Rlwe = trlwe_core_params<Torus, 4>;

  const double e_lhs = 0.5;
  const double e_rhs = 0.25;

  double bound = NoisePolicy<torqus::leveled::Sub<Rlwe>>::compute(e_lhs, e_rhs);
  EXPECT_DOUBLE_EQ(bound, ExpectedBound(e_lhs + e_rhs));
}

TEST(NoiseFormulaTest, ExternalProductAppliesDecompositionCoefficients) {
  // bound = 2*l*N*(B/2)*e_gsw + (1+N)*eps + e_rhs
  constexpr uint32_t N = 4, B = 4, l = 2;
  constexpr uint32_t Bbit = std::bit_width(B - 1);
  using Torus = ModTorus<16>;
  using Rlwe = trlwe_core_params<Torus, N>;
  using Decomp = dcp_params<B, l>;

  const double e_gsw = 0.5;
  const double e_rhs = 0.25;

  double bound =
      NoisePolicy<torqus::bootstrap::ExternalProduct<Rlwe, Decomp>>::compute(
          e_gsw, e_rhs);

  double expected = (2.0 * l * N * static_cast<double>(B) / 2.0) * e_gsw +
                    (1 + N) * Eps(Bbit, l) + e_rhs;
  EXPECT_DOUBLE_EQ(bound, ExpectedBound(expected));
}

TEST(NoiseFormulaTest, CMuxUsesMaxOfInputsWhenRhsLarger) {
  // bound = 2*l*N*(B/2)*e_selector + (1+N)*eps + max(e_lhs, e_rhs)
  constexpr uint32_t N = 4, B = 4, l = 2;
  constexpr uint32_t Bbit = std::bit_width(B - 1);
  using Torus = ModTorus<16>;
  using Rlwe = trlwe_core_params<Torus, N>;
  using Decomp = dcp_params<B, l>;

  const double e_selector = 0.5;
  const double e_lhs = 0.125;
  const double e_rhs = 0.375;  // larger than e_lhs

  double bound = NoisePolicy<torqus::bootstrap::CMux<Rlwe, Decomp>>::compute(
      e_selector, e_lhs, e_rhs);

  double expected = (2.0 * l * N * static_cast<double>(B) / 2.0) * e_selector +
                    (1 + N) * Eps(Bbit, l) + std::max(e_lhs, e_rhs);
  EXPECT_DOUBLE_EQ(bound, ExpectedBound(expected));
}

TEST(NoiseFormulaTest, CMuxUsesMaxOfInputsWhenLhsLarger) {
  // Same as above with lhs/rhs bounds swapped, so a max() bug that always
  // picks one fixed argument (rather than the actual larger one) shows up
  // as a wrong result in at least one of this pair of tests.
  constexpr uint32_t N = 4, B = 4, l = 2;
  constexpr uint32_t Bbit = std::bit_width(B - 1);
  using Torus = ModTorus<16>;
  using Rlwe = trlwe_core_params<Torus, N>;
  using Decomp = dcp_params<B, l>;

  const double e_selector = 0.5;
  const double e_lhs = 0.375;  // larger than e_rhs
  const double e_rhs = 0.125;

  double bound = NoisePolicy<torqus::bootstrap::CMux<Rlwe, Decomp>>::compute(
      e_selector, e_lhs, e_rhs);

  double expected = (2.0 * l * N * static_cast<double>(B) / 2.0) * e_selector +
                    (1 + N) * Eps(Bbit, l) + std::max(e_lhs, e_rhs);
  EXPECT_DOUBLE_EQ(bound, ExpectedBound(expected));
}

namespace {

// Shared by BlindRotate and GateBootstrap below: bound = n*2*l*N*(B/2)*e_bk +
// n*(1+N)*eps. GateBootstrap's own noise contribution is exactly
// BlindRotate's, since its Add(offset, SampleExtract(rot)) step is otherwise
// noise-free.
double ExpectedBlindRotateBound(uint32_t n, uint32_t N, uint32_t B, uint32_t l,
                                double e_bk) {
  uint32_t Bbit = static_cast<uint32_t>(std::bit_width(B - 1));
  return (static_cast<double>(n) * 2.0 * l * N * static_cast<double>(B) / 2.0) *
             e_bk +
         n * (1 + N) * Eps(Bbit, l);
}

}  // namespace

TEST(NoiseFormulaTest, BlindRotateScalesKeyNoiseByN) {
  constexpr uint32_t n = 3, N = 4, B = 4, l = 2;
  using Torus = ModTorus<16>;
  using Lwe = tlwe_core_params<Torus, n>;
  using Rlwe = trlwe_core_params<Torus, N>;
  using Decomp = dcp_params<B, l>;

  const double e_bk = 0.5;

  double bound =
      NoisePolicy<torqus::bootstrap::BlindRotate<Lwe, Rlwe, Decomp>>::compute(
          e_bk);
  EXPECT_DOUBLE_EQ(bound,
                   ExpectedBound(ExpectedBlindRotateBound(n, N, B, l, e_bk)));
}

TEST(NoiseFormulaTest, GateBootstrapMatchesBlindRotateFormula) {
  constexpr uint32_t n = 3, N = 4, B = 4, l = 2;
  using Torus = ModTorus<16>;
  using Lwe = tlwe_core_params<Torus, n>;
  using Rlwe = trlwe_core_params<Torus, N>;
  using Decomp = dcp_params<B, l>;

  const double e_bk = 0.5;

  double bound =
      NoisePolicy<torqus::bootstrap::GateBootstrap<Lwe, Rlwe, Decomp>>::compute(
          e_bk);
  EXPECT_DOUBLE_EQ(bound,
                   ExpectedBound(ExpectedBlindRotateBound(n, N, B, l, e_bk)));
}

TEST(NoiseFormulaTest, KeySwitchCombinesSrcBoundAndKeyNoise) {
  // bound = e_src + N*t*(K/2)*e_ksk + N*eps, N = Src::n here (not Dst::n);
  // K/2 bounds a balanced digit in [-K/2, K/2).
  constexpr uint32_t srcN = 5, dstN = 3, K = 4, t = 2;
  constexpr uint32_t Kbit = std::bit_width(K - 1);
  using Torus = ModTorus<16>;
  using Src = tlwe_core_params<Torus, srcN>;
  using Dst = tlwe_core_params<Torus, dstN>;
  using Kst = kst_params<K, t>;

  const double e_src = 0.5;
  const double e_ksk = 0.25;

  double bound =
      NoisePolicy<torqus::leveled::KeySwitch<Src, Dst, Kst>>::compute(e_src,
                                                                      e_ksk);

  double expected = e_src +
                    (static_cast<double>(srcN) * t * (0.5 * K)) * e_ksk +
                    srcN * Eps(Kbit, t);
  EXPECT_DOUBLE_EQ(bound, ExpectedBound(expected));
}

TEST(NoiseFormulaTest, KeySwitchAddsModSwitchRoundingWhenNarrowing) {
  // From ModTorus<32> to ModTorus<16>, mod_switch rounds b() and the srcN
  // a()[i] to 2^-16 each: the bound gains (srcN + 1) * 2^-17.
  constexpr uint32_t srcN = 5, dstN = 3, K = 4, t = 2;
  constexpr uint32_t Kbit = std::bit_width(K - 1);
  using SrcTorus = ModTorus<32>;
  using DstTorus = ModTorus<16>;
  using Src = tlwe_core_params<SrcTorus, srcN>;
  using Dst = tlwe_core_params<DstTorus, dstN>;
  using Kst = kst_params<K, t>;

  const double e_src = 0.5;
  const double e_ksk = 0.25;

  double bound =
      NoisePolicy<torqus::leveled::KeySwitch<Src, Dst, Kst>>::compute(e_src,
                                                                      e_ksk);

  double expected = e_src +
                    (static_cast<double>(srcN) * t * (0.5 * K)) * e_ksk +
                    srcN * Eps(Kbit, t) + (srcN + 1) * std::ldexp(1.0, -17);
  EXPECT_DOUBLE_EQ(bound, ExpectedBound(expected));
}
