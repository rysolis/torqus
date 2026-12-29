#include <gtest/gtest.h>

#include <random>

#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly.hpp"
#include "torqus/algebra/vector.hpp"

#include "torqus/params.hpp"
#include "torqus/utility/secret_holder.hpp"

using namespace torqus;

namespace secret_holder_test {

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
}  // namespace secret_holder_test

template <typename T>
class SecretHolderTest : public ::testing::Test {
 protected:
  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  std::mt19937 eng_{0};
  using lwe_params = T::context::lwe_params;
  using rlwe_params = T::context::rlwe_params;
  void SetUp() override {
    // nothing to do
  }
};

TYPED_TEST_SUITE(SecretHolderTest, secret_holder_test::TestContexts);

TYPED_TEST(SecretHolderTest, ConvertSecret) {
  using Lwe = typename TypeParam::context::lwe_params;
  using Rlwe = typename TypeParam::context::rlwe_params;

  SecretHolder<Rlwe::N> rlwe(this->eng_);
  // Lwe::n == Rlwe::N in every context here, so this deliberately exercises
  // SecretHolder's copy constructor rather than avoiding the copy.
  // NOLINTNEXTLINE(performance-unnecessary-copy-initialization)
  SecretHolder<Lwe::n> lwe(rlwe);

  std::cout << "\n=== SecretHolder Test ===\n";
  if (TypeParam::verbose) {
    std::cout << "GLWE Secret: " << rlwe.get() << "\n";
    std::cout << "LWE Secret:  " << lwe.get() << "\n";
  }
  for (size_t i = 0; i < Lwe::n; ++i) {
    EXPECT_EQ(lwe.get()[i], rlwe.get()[i]);
  }
}