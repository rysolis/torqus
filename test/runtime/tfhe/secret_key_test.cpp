#include <gtest/gtest.h>

#include <cstddef>
#include <iostream>
#include <random>

#include "torqus/primitive/torus.hpp"

#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"

using namespace torqus;

namespace secret_key_test {

template <typename Ctx, bool Verbose = true>
struct TestConfig {
  using context = Ctx;
  static constexpr bool verbose = Verbose;
};

template <typename Lwe, typename Rlwe>
struct ParameterSet {
  using lwe_params = Lwe;
  using rlwe_params = Rlwe;
};

using Ctx1 = ParameterSet<lwe_params<tlwe_core_params<ModTorus<16>, 32>>,
                          rlwe_params<trlwe_core_params<ModTorus<16>, 32>>>;

using Ctx2 = ParameterSet<lwe_params<tlwe_core_params<ModTorus<32>, 1024>>,
                          rlwe_params<trlwe_core_params<ModTorus<32>, 1024>>>;

using TestContexts =
    ::testing::Types<TestConfig<Ctx1>, TestConfig<Ctx2, false>>;
}  // namespace secret_key_test

template <typename T>
class SecretKeyTest : public ::testing::Test {
 protected:
  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  std::mt19937 eng_{0};
  using lwe_params = T::context::lwe_params;
  using rlwe_params = T::context::rlwe_params;
  void SetUp() override {
    // nothing to do
  }
};

TYPED_TEST_SUITE(SecretKeyTest, secret_key_test::TestContexts);

TYPED_TEST(SecretKeyTest, AsSharesTheSecret) {
  using Lwe = typename TypeParam::context::lwe_params;
  using Rlwe = typename TypeParam::context::rlwe_params;

  const SecretKey<Rlwe> rlwe(this->eng_);
  const SecretKey<Lwe> lwe = rlwe.template as<Lwe>();

  const auto* rlwe_secret = rlwe.buffer().shared().get();
  const auto* lwe_secret = lwe.buffer().shared().get();
  if (TypeParam::verbose) {
    std::cout << "GLWE Secret: " << rlwe_secret << "\n";
    std::cout << "LWE Secret:  " << lwe_secret << "\n";
  }
  EXPECT_EQ(lwe_secret, rlwe_secret);
  for (size_t i = 0; i < Lwe::n; ++i) {
    EXPECT_LE(lwe_secret[i], 1U);
  }
}
