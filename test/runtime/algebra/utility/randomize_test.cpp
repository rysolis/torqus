#include "torqus/algebra/utility/randomize.hpp"
#include <gtest/gtest.h>

#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <random>

#include "torqus/primitive/torus.hpp"

using namespace torqus;

namespace {

// The error a ModTorus value stands for, as a signed multiple of 2^-qbit.
template <typename Torus>
int64_t signed_error(const Torus& t) {
  using Word = typename Torus::raw_value_type;
  const Word v = t.value();
  const Word half = Word{1} << (Torus::qbit - 1);
  if (v < half) {
    return static_cast<int64_t>(v);
  }
  return -static_cast<int64_t>(static_cast<Word>(Torus::mask() - v) + 1);
}

}  // namespace

// alpha 0, as zero_noise (test/support/params.hpp) has, gives no error and
// draws nothing from the engine.
TEST(GaussianNoiseTest, ZeroAlphaGivesZero) {
  using Torus = ModTorus<32>;
  std::mt19937 eng(0);  // NOLINT(bugprone-random-generator-seed)
  std::mt19937 untouched = eng;

  EXPECT_EQ(gaussian_noise<Torus>(eng, 0.0), Torus{});
  EXPECT_EQ(eng, untouched);
}

// With QBit filling the word, an error closer to 0 than 2^-qbit must still
// come out next to 0, not at 1/2.
TEST(GaussianNoiseTest, FullWordTorusStaysNearZero) {
  using Torus = ModTorus<64, uint64_t>;
  std::mt19937_64 eng(0);  // NOLINT(bugprone-random-generator-seed)
  const double alpha = std::ldexp(1.0, -48);
  const int64_t bound = int64_t{1} << 22;  // 64 standard deviations

  for (int i = 0; i < 200000; ++i) {
    const int64_t e = signed_error(gaussian_noise<Torus>(eng, alpha));
    ASSERT_LT(std::abs(e), bound) << "sample " << i;
  }
}

// A negative error is rounded to the nearest multiple of 2^-qbit, as a
// positive one is, not to a multiple of the spacing of doubles below 1.
TEST(GaussianNoiseTest, NegativeErrorsKeepFullPrecision) {
  using Torus = ModTorus<64, uint64_t>;
  std::mt19937_64 eng(0);  // NOLINT(bugprone-random-generator-seed)
  const double alpha = std::ldexp(1.0, -40);

  int coarse = 0;
  int negative = 0;
  for (int i = 0; i < 1000; ++i) {
    const int64_t e = signed_error(gaussian_noise<Torus>(eng, alpha));
    if (e < 0) {
      ++negative;
      coarse += (e % 2048 == 0) ? 1 : 0;
    }
  }
  EXPECT_GT(negative, 0);
  EXPECT_LT(coarse, negative);
}

TEST(GaussianNoiseTest, StandardDeviationMatchesAlpha) {
  using Torus = ModTorus<32>;
  std::mt19937_64 eng(0);  // NOLINT(bugprone-random-generator-seed)
  const double alpha = std::ldexp(1.0, -15);
  constexpr int samples = 100000;

  double sum = 0.0;
  double sum_sq = 0.0;
  for (int i = 0; i < samples; ++i) {
    const double e = std::ldexp(
        static_cast<double>(signed_error(gaussian_noise<Torus>(eng, alpha))),
        -static_cast<int>(Torus::qbit));
    sum += e;
    sum_sq += e * e;
  }
  const double mean = sum / samples;
  const double stddev = std::sqrt(sum_sq / samples - mean * mean);
  EXPECT_NEAR(mean, 0.0, 5.0 * alpha / std::sqrt(samples));
  EXPECT_NEAR(stddev / alpha, 1.0, 0.02);
}
