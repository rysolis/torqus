#include <gtest/gtest.h>

#include <cstdint>

#include "torqus/primitive/modint.hpp"
#include "torqus/primitive/torus.hpp"

#include "torqus/algebra/poly.hpp"
#include "torqus/algebra/utility/utility.hpp"
#include "torqus/algebra/vector.hpp"

using namespace torqus;

// A Vector or Poly of ModInt<P> holds every raw value below P, however its
// elements were written.

namespace {

using Zp = ModInt<7>;

template <typename C>
void expect_reduced(const C& c) {
  for (size_t i = 0; i < c.size(); ++i) {
    EXPECT_LT(c.data()[i], Zp::mod) << "at " << i;
  }
}

}  // namespace

TEST(ReducedStorageTest, PolyFromIntegersHoldsResidues) {
  uint32_t raw[] = {6, 7, 15, 0xFFFFFFFFu};
  Poly<Zp, 4> p(std::begin(raw), std::end(raw));

  expect_reduced(p);
  for (size_t i = 0; i < p.size(); ++i) {
    EXPECT_EQ(Zp(raw[i]), p[i]);
  }
}

TEST(ReducedStorageTest, VectorFromIntegersHoldsResidues) {
  uint32_t raw[] = {6, 7, 15, 0xFFFFFFFFu};
  Vector<Zp, 4> v(std::begin(raw), std::end(raw));

  expect_reduced(v);
  for (size_t i = 0; i < v.size(); ++i) {
    EXPECT_EQ(Zp(raw[i]), v[i]);
  }
}

TEST(ReducedStorageTest, GeneratorReturningIntegersHoldsResidues) {
  Poly<Zp, 4> p([](size_t i) { return static_cast<uint32_t>(10 + i); });
  Vector<Zp, 4> v([] { return -1; });

  expect_reduced(p);
  expect_reduced(v);
  for (size_t i = 0; i < p.size(); ++i) {
    EXPECT_EQ(Zp(static_cast<uint32_t>(10 + i)), p[i]);
    EXPECT_EQ(Zp(6), v[i]);
  }
}

TEST(ReducedStorageTest, InterpretAsCopyHoldsResidues) {
  using Torus = ModTorus<16>;
  Poly<Torus, 3> src{Torus(8), Torus(100), Torus(0xFFFF)};

  Poly<Zp, 3> dst = interpret_as<Zp>(src);

  expect_reduced(dst);
  for (size_t i = 0; i < dst.size(); ++i) {
    EXPECT_EQ(Zp(src.data()[i]), dst[i]);
  }
}

TEST(ReducedStorageTest, InterpretAsMoveReducesInPlace) {
  using Torus = ModTorus<16>;
  Poly<Torus, 3> src{Torus(8), Torus(100), Torus(0xFFFF)};
  const uint32_t raw[] = {8, 100, 0xFFFF};
  auto* buffer = src.data();

  Poly<Zp, 3> dst = interpret_as<Zp>(std::move(src));

  EXPECT_EQ(buffer, dst.data());
  expect_reduced(dst);
  for (size_t i = 0; i < dst.size(); ++i) {
    EXPECT_EQ(Zp(raw[i]), dst[i]);
  }
}

TEST(ReducedStorageTest, EqualValuesCompareEqual) {
  uint32_t big[] = {7, 8, 9};
  uint32_t small[] = {0, 1, 2};

  const Poly<Zp, 3> from_big(std::begin(big), std::end(big));
  const Poly<Zp, 3> from_small(std::begin(small), std::end(small));
  EXPECT_EQ(from_big, from_small);
}

TEST(ReducedStorageTest, FromReducedKeepsRawValue) {
  for (uint32_t r = 0; r < Zp::mod; ++r) {
    EXPECT_EQ(Zp(r), Zp::from_reduced(r));
    EXPECT_EQ(r, Zp::from_reduced(r).value());
  }
  using Z0 = ModInt<0, uint32_t>;
  EXPECT_EQ(Z0(0xFFFFFFFFu), Z0::from_reduced(0xFFFFFFFFu));
}
