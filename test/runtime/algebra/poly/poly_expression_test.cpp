#include <gtest/gtest.h>

#include <cstdint>

#include "torqus/primitive/torus.hpp"

#include "torqus/algebra/poly.hpp"
#include "torqus/algebra/rotate.hpp"

using namespace torqus;

namespace poly_expression_test {

using Torus = ModTorus<16>;
constexpr uint32_t N = 4;
using P = Poly<Torus, N>;

}  // namespace poly_expression_test

using namespace poly_expression_test;

// X^m * p mod (X^N + 1): coefficients pushed past X^(N-1) come back negated.
TEST(PolyExpressionTest, RotateMultipliesByPowerOfX) {
  const P p{Torus(1), Torus(2), Torus(3), Torus(4)};

  EXPECT_EQ(p, P(rotate(p, 0)));
  EXPECT_EQ((P{-Torus(4), Torus(1), Torus(2), Torus(3)}), P(rotate(p, 1)));
  EXPECT_EQ((P{-Torus(1), -Torus(2), -Torus(3), -Torus(4)}), P(rotate(p, N)));
  // X^(2N) = 1.
  EXPECT_EQ(p, P(rotate(p, 2 * N)));
}

TEST(PolyExpressionTest, RotateMinusItselfIsComputedCoefficientwise) {
  const P p{Torus(1), Torus(2), Torus(3), Torus(4)};

  // (X - 1) * p = (-4 - 1, 1 - 2, 2 - 3, 3 - 4).
  const P expected{-Torus(5), -Torus(1), -Torus(1), -Torus(1)};
  EXPECT_EQ(expected, P(rotate(p, 1) - p));
}

TEST(PolyExpressionTest, AccumulateExpression) {
  P p{Torus(1), Torus(2), Torus(3), Torus(4)};
  const P q{Torus(1), Torus(1), Torus(1), Torus(1)};

  // rotate(q, 1) + q = (0, 2, 2, 2).
  p += rotate(q, 1) + q;
  EXPECT_EQ((P{Torus(1), Torus(4), Torus(5), Torus(6)}), p);
}

// An expression reading the polynomial it is added or assigned to sees that
// polynomial as it was before.
TEST(PolyExpressionTest, ExpressionReadingItsTarget) {
  P p{Torus(1), Torus(2), Torus(3), Torus(4)};

  p += rotate(p, 1);
  EXPECT_EQ((P{-Torus(3), Torus(3), Torus(5), Torus(7)}), p);

  p -= rotate(p, 1) - p;
  // rotate(p, 1) - p = (-7 + 3, -3 - 3, 3 - 5, 5 - 7) = (-4, -6, -2, -2).
  EXPECT_EQ((P{Torus(1), Torus(9), Torus(7), Torus(9)}), p);

  p = rotate(p, 1);
  EXPECT_EQ((P{-Torus(9), Torus(1), Torus(9), Torus(7)}), p);
}
