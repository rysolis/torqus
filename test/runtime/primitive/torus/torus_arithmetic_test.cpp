#include <gtest/gtest.h>

#include <cmath>
#include <cstdint>
#include <vector>

#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

using namespace torqus;

namespace modtorus_arithmetic_test {
struct Ctx1 {
  using torus_type = ModTorus<8>;
};
struct Ctx2 {
  using torus_type = ModTorus<16>;
};
struct Ctx3 {
  using torus_type = ModTorus<32>;
};
// QBit=64 exercises the "qbit spans the full native word width" sentinel
// path (see torqus/math/modswitch.hpp).
struct Ctx4 {
  using torus_type = ModTorus<64>;
};
using TestContexts = ::testing::Types<Ctx1, Ctx2, Ctx3, Ctx4>;
}  // namespace modtorus_arithmetic_test

template <typename Ctx>
class ModTorusArithmeticTest : public ::testing::Test {
 protected:
  using Torus = typename Ctx::torus_type;

  struct TestCase {
    Torus lhs;
    Torus rhs;
  };

  [[nodiscard]] std::vector<TestCase> cases() {
    return {
        {Torus(1), Torus(2)},
        {Torus(Torus::raw_max()), Torus(1)},
        {Torus(0), Torus(Torus::raw_max())},
    };
  }
};

TYPED_TEST_SUITE(ModTorusArithmeticTest,
                 modtorus_arithmetic_test::TestContexts);

TYPED_TEST(ModTorusArithmeticTest, AdditionCorrectness) {
  using Torus = typename TypeParam::torus_type;

  for (const auto& tc : this->cases()) {
    Torus lhs = tc.lhs;
    Torus rhs = tc.rhs;

    Torus res = lhs + rhs;

    EXPECT_EQ(static_cast<typename Torus::raw_value_type>(res),
              (static_cast<typename Torus::raw_value_type>(tc.lhs) +
               static_cast<typename Torus::raw_value_type>(tc.rhs)) &
                  Torus::mask());
  }
}

TYPED_TEST(ModTorusArithmeticTest, SubtractionCorrectness) {
  using Torus = typename TypeParam::torus_type;

  for (const auto& tc : this->cases()) {
    Torus lhs = tc.lhs;
    Torus rhs = tc.rhs;

    Torus res = lhs - rhs;

    EXPECT_EQ(static_cast<typename Torus::raw_value_type>(res),
              (static_cast<typename Torus::raw_value_type>(tc.lhs) -
               static_cast<typename Torus::raw_value_type>(tc.rhs)) &
                  Torus::mask());
  }
}

TYPED_TEST(ModTorusArithmeticTest, AdditionAssignmentCorrectness) {
  using Torus = typename TypeParam::torus_type;

  for (const auto& tc : this->cases()) {
    Torus lhs = tc.lhs;
    Torus rhs = tc.rhs;

    lhs += rhs;

    EXPECT_EQ(static_cast<typename Torus::raw_value_type>(lhs),
              (static_cast<typename Torus::raw_value_type>(tc.lhs) +
               static_cast<typename Torus::raw_value_type>(tc.rhs)) &
                  Torus::mask());
  }
}

TYPED_TEST(ModTorusArithmeticTest, SubtractionAssignmentCorrectness) {
  using Torus = typename TypeParam::torus_type;

  for (const auto& tc : this->cases()) {
    Torus lhs = tc.lhs;
    Torus rhs = tc.rhs;

    lhs -= rhs;

    EXPECT_EQ(static_cast<typename Torus::raw_value_type>(lhs),
              (static_cast<typename Torus::raw_value_type>(tc.lhs) -
               static_cast<typename Torus::raw_value_type>(tc.rhs)) &
                  Torus::mask());
  }
}
// The distance to 0 is exact down to one step of 2^-qbit, on either side of
// 0, also for a 64-bit torus.
TYPED_TEST(ModTorusArithmeticTest, InfinityNormResolvesOneStep) {
  using Torus = typename TypeParam::torus_type;
  using Raw = typename Torus::raw_value_type;
  const double step = std::ldexp(1.0, -static_cast<int>(Torus::qbit));

  EXPECT_EQ(0.0, infinity_norm(Torus(0)));
  EXPECT_EQ(step, infinity_norm(Torus(1)));
  EXPECT_EQ(step, infinity_norm(Torus(Torus::raw_max())));
  EXPECT_EQ(step, infinity_norm(Torus(0) - Torus(1)));
  EXPECT_EQ(2 * step, infinity_norm(Torus(Torus::raw_max() - 1)));
  EXPECT_EQ(0.5, infinity_norm(Torus(Raw{1} << (Torus::qbit - 1))));
}

// With a word narrower than int, Word * Word would be promoted to int, where
// 0xFFFF * 0xFFFF overflows; the product is 1 modulo 2^16.
TEST(ModTorusMultiplicationTest, UIntTimesModTorusNarrowWord) {
  using Torus = ModTorus<16, uint16_t>;
  EXPECT_EQ(1U,
            (BasicUInt<uint16_t>(uint16_t{0xFFFF}) * Torus(0xFFFF)).value());
}
