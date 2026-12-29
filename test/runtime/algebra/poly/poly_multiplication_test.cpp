#include <gtest/gtest.h>

#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly.hpp"
#include "torqus/algebra/poly_mul.hpp"

using namespace torqus;

namespace multiplication_test {

struct Ctx1 {
  using Torus = ModTorus<16>;
  static constexpr uint32_t N = 4;
};

using TestContexts = ::testing::Types<Ctx1>;

}  // namespace multiplication_test

template <typename Ctx>
class MultiplicationTest : public ::testing::Test {};

TYPED_TEST_SUITE(MultiplicationTest, multiplication_test::TestContexts);

TYPED_TEST(MultiplicationTest, IdentityCorrectly) {
  using Ctx = TypeParam;
  using Torus = typename Ctx::Torus;

  Poly<UInt, Ctx::N> lhs{UInt(1), UInt(0), UInt(0), UInt(0)};
  Poly<Torus, Ctx::N> rhs{Torus(2), Torus(2), Torus(2), Torus(2)};

  Poly<Torus, Ctx::N> expected{Torus(2), Torus(2), Torus(2), Torus(2)};
  Poly<Torus, Ctx::N> result = SchoolbookPolyMul::multiply(lhs, rhs);

  EXPECT_EQ(expected.size(), result.size());
  EXPECT_EQ(expected, result);
}

TYPED_TEST(MultiplicationTest, ZeroPolynomial) {
  using Ctx = TypeParam;
  using Torus = typename Ctx::Torus;
  Poly<UInt, Ctx::N> lhs{UInt(0), UInt(0), UInt(0), UInt(0)};
  Poly<Torus, Ctx::N> rhs{Torus(2), Torus(2), Torus(2), Torus(2)};

  Poly<Torus, Ctx::N> expected{Torus(0), Torus(0), Torus(0), Torus(0)};
  Poly<Torus, Ctx::N> result = SchoolbookPolyMul::multiply(lhs, rhs);

  EXPECT_EQ(expected.size(), result.size());
  EXPECT_EQ(expected, result);
}

TYPED_TEST(MultiplicationTest, WrapAround) {
  using Ctx = TypeParam;
  using Torus = typename Ctx::Torus;
  Poly<UInt, Ctx::N> lhs{UInt(0), UInt(1), UInt(0), UInt(0)};
  Poly<Torus, Ctx::N> rhs{Torus(5), Torus(6), Torus(7), Torus(8)};

  Poly<Torus, Ctx::N> expected{Torus(Torus::raw_max() - 7), Torus(5), Torus(6),
                               Torus(7)};

  Poly<Torus, Ctx::N> result = SchoolbookPolyMul::multiply(lhs, rhs);

  EXPECT_EQ(expected.size(), result.size());
  EXPECT_EQ(expected, result);
}

TYPED_TEST(MultiplicationTest, DoubleApply) {
  using Ctx = TypeParam;
  using Torus = typename Ctx::Torus;
  Poly<UInt, Ctx::N> lhs{UInt(0), UInt(1), UInt(0), UInt(0)};
  Poly<Torus, Ctx::N> rhs{Torus(5), Torus(6), Torus(7), Torus(8)};

  Poly<Torus, Ctx::N> expected{Torus(Torus::raw_max() - 6),
                               Torus(Torus::raw_max() - 7), Torus(5), Torus(6)};

  Poly<Torus, Ctx::N> result =
      SchoolbookPolyMul::multiply(lhs, SchoolbookPolyMul::multiply(lhs, rhs));

  EXPECT_EQ(expected.size(), result.size());
  EXPECT_EQ(expected, result);
}

TYPED_TEST(MultiplicationTest, AssignOverwrites) {
  using Ctx = TypeParam;
  using Torus = typename Ctx::Torus;
  Poly<UInt, Ctx::N> lhs{UInt(1), UInt(0), UInt(0), UInt(0)};
  Poly<Torus, Ctx::N> rhs{Torus(2), Torus(2), Torus(2), Torus(2)};

  Poly<Torus, Ctx::N> expected{Torus(2), Torus(2), Torus(2), Torus(2)};
  Poly<Torus, Ctx::N> result{Torus(100), Torus(100), Torus(100), Torus(100)};
  result = SchoolbookPolyMul::multiply(lhs, rhs);

  EXPECT_EQ(expected, result);
}

TYPED_TEST(MultiplicationTest, AssignAliasedOperand) {
  using Ctx = TypeParam;
  using Torus = typename Ctx::Torus;
  Poly<UInt, Ctx::N> lhs{UInt(0), UInt(1), UInt(0), UInt(0)};
  Poly<Torus, Ctx::N> result{Torus(5), Torus(6), Torus(7), Torus(8)};

  Poly<Torus, Ctx::N> expected{Torus(Torus::raw_max() - 7), Torus(5), Torus(6),
                               Torus(7)};
  result = SchoolbookPolyMul::multiply(lhs, result);

  EXPECT_EQ(expected, result);
}

TYPED_TEST(MultiplicationTest, AccumulateAliasedOperand) {
  using Ctx = TypeParam;
  using Torus = typename Ctx::Torus;
  Poly<UInt, Ctx::N> lhs{UInt(0), UInt(1), UInt(0), UInt(0)};
  Poly<Torus, Ctx::N> result{Torus(5), Torus(6), Torus(7), Torus(8)};

  // result + X * result, with X * result = (-8, 5, 6, 7).
  Poly<Torus, Ctx::N> expected{Torus(Torus::raw_max() - 2), Torus(11),
                               Torus(13), Torus(15)};
  result += SchoolbookPolyMul::multiply(lhs, result);

  EXPECT_EQ(expected, result);
}
