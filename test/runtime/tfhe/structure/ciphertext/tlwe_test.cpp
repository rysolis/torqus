#include "torqus/structure/ciphertext/tlwe.hpp"
#include <gtest/gtest.h>

#include "torqus/primitive/torus.hpp"

#include "torqus/algebra/poly.hpp"

#include "torqus/params.hpp"

using namespace torqus;

namespace tlwe_basic_test {

template <typename Ctx, bool Verbose = true>
struct TestConfig {
  using context = Ctx;
  static constexpr bool verbose = Verbose;
};

template <typename T>
struct ParameterSet {
  using Params = T;
};

using Ctx1 = ParameterSet<lwe_params<tlwe_core_params<ModTorus<16>, 10>>>;
using Ctx2 = ParameterSet<lwe_params<tlwe_core_params<ModTorus<32>, 100>>>;

using TestContexts = ::testing::Types<TestConfig<Ctx1>, TestConfig<Ctx2>>;

}  // namespace tlwe_basic_test

template <typename Ctx>
class TlweBasicTest : public ::testing::Test {};

TYPED_TEST_SUITE(TlweBasicTest, tlwe_basic_test::TestContexts);

TYPED_TEST(TlweBasicTest, Constructor) {
  using Params = TypeParam::context::Params;

  using Torus = Params::torus_type;
  constexpr uint32_t n = Params::n;

  TLWE<Torus, n> tlwe;

  for (size_t i = 0; i < n; ++i) {
    EXPECT_EQ(Torus(0), tlwe.a()[i]);
  }
  EXPECT_EQ(Torus(0), tlwe.b());
}
