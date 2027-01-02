#include "torqus/utility/detail/secret_poly.hpp"
#include <gtest/gtest.h>

#include <cstdint>

#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly.hpp"
#include "torqus/algebra/poly_mul.hpp"

using namespace torqus;

template <typename Torus>
class SecretPolyTest : public ::testing::Test {};

using SecretPolyTori =
    ::testing::Types<ModTorus<16>, ModTorus<32>, ModTorus<64, uint64_t>>;
TYPED_TEST_SUITE(SecretPolyTest, SecretPolyTori);

// add_product_to adds the same product SchoolbookPolyMul gives for a Poly with
// the same coefficients, and sub_product_from takes it away again.
TYPED_TEST(SecretPolyTest, AccumulatesTheProduct) {
  using Torus = TypeParam;
  using Word = uint_for_t<Torus>;
  using Raw = typename Word::raw_value_type;
  using TorusRaw = typename Torus::raw_value_type;
  constexpr uint32_t N = 4;

  const Raw coeffs[N] = {1, 0, static_cast<Raw>(-1), 1};
  const detail::SecretPoly<Word, N> secret(coeffs, coeffs + N);
  const Poly<Word, N> plain(coeffs, coeffs + N);

  Poly<Torus, N> a;
  Poly<Torus, N> b;
  for (uint32_t i = 0; i < N; ++i) {
    a[i] = Torus(static_cast<TorusRaw>((3 * i) + 1));
    b[i] = Torus(static_cast<TorusRaw>(100 + i));
  }

  Poly<Torus, N> got = b;
  Poly<Torus, N> want = b;
  secret.add_product_to(got, a);
  want += SchoolbookPolyMul::multiply(plain, a);
  EXPECT_EQ(got, want);

  secret.sub_product_from(got, a);
  EXPECT_EQ(got, b);
}
