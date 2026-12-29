#include <gtest/gtest.h>

#include <cstdint>
#include <stdexcept>

#include "torqus/primitive/torus.hpp"

#include "torqus/cipher.hpp"

using namespace torqus;

namespace dial_test {
struct Ctx1 {
  using torus_type = ModTorus<8>;
};
struct Ctx2 {
  using torus_type = ModTorus<16>;
};
struct Ctx3 {
  using torus_type = ModTorus<32>;
};
struct Ctx4 {
  using torus_type = ModTorus<64, uint64_t>;
};
using TestContexts = ::testing::Types<Ctx1, Ctx2, Ctx3, Ctx4>;
}  // namespace dial_test

template <typename Ctx>
class DialTest : public ::testing::Test {};

TYPED_TEST_SUITE(DialTest, dial_test::TestContexts);

// Dial<4>'s ticks 0 and 1 are the {0, 1/4} encoding torqus/gate/Hom* use (see
// hom_and_test.cpp's Torus(0u) / Torus(1u, 4u) literals).
TYPED_TEST(DialTest, BoolMatchesExistingGateConvention) {
  using Torus = typename TypeParam::torus_type;

  EXPECT_EQ(to_torus<Torus>(Dial<4>(0)), Torus(0u));
  EXPECT_EQ(to_torus<Torus>(Dial<4>(1)), Torus(1u, 4u));
  EXPECT_EQ(Dial<4>(false).index(), 0u);
  EXPECT_EQ(Dial<4>(true).index(), 1u);
}

// Tick i sits at i / Resolution of the circle, and a Dial looking at that
// value reads tick i, for power-of-two and other resolutions alike.
template <typename Torus, uint32_t Resolution>
void expect_ticks_round_trip() {
  for (uint32_t i = 0; i < Resolution; ++i) {
    const Torus value = to_torus<Torus>(Dial<Resolution>(i));
    EXPECT_EQ(value, Torus(i, Resolution));
    EXPECT_EQ(Dial<Resolution>(value).index(), i);
  }
}

TYPED_TEST(DialTest, TicksRoundTrip) {
  using Torus = typename TypeParam::torus_type;
  expect_ticks_round_trip<Torus, 4>();
  expect_ticks_round_trip<Torus, 8>();
  expect_ticks_round_trip<Torus, 9>();
}

// A value off its tick by less than margin() still reads as that tick. Tick
// 0 covers the wraparound: a value just below 0 lands just under 1.
template <typename Torus, uint32_t Resolution>
void expect_offset_within_margin_reads_the_tick() {
  const Torus offset = to_torus<Torus>(Dial<64>(1));
  for (uint32_t i = 0; i < Resolution; ++i) {
    Torus above = to_torus<Torus>(Dial<Resolution>(i));
    above += offset;
    EXPECT_EQ(Dial<Resolution>(above).index(), i);

    Torus below = to_torus<Torus>(Dial<Resolution>(i));
    below -= offset;
    EXPECT_EQ(Dial<Resolution>(below).index(), i);
  }
}

TYPED_TEST(DialTest, WobbleWithinMarginReadsTheTick) {
  using Torus = typename TypeParam::torus_type;
  expect_offset_within_margin_reads_the_tick<Torus, 4>();
  expect_offset_within_margin_reads_the_tick<Torus, 9>();
}

// A value exactly halfway between two ticks rounds up to the next one.
TYPED_TEST(DialTest, HalfwayReadsTheNextTick) {
  using Torus = typename TypeParam::torus_type;
  EXPECT_EQ(Dial<4>(Torus(1u, 8u)).index(), 1u);
  EXPECT_EQ(Dial<4>(Torus(7u, 8u)).index(), 0u);
}

// A Dial built around a value off its tick keeps only the tick, not the
// offset.
TYPED_TEST(DialTest, KeepsOnlyTheTick) {
  using Torus = typename TypeParam::torus_type;
  Torus off_tick = to_torus<Torus>(Dial<4>(1));
  off_tick += to_torus<Torus>(Dial<64>(1));
  EXPECT_EQ(to_torus<Torus>(Dial<4>(off_tick)), Torus(1u, 4u));
}

TYPED_TEST(DialTest, MarginIsHalfTheTickSpacing) {
  using Torus = typename TypeParam::torus_type;
  EXPECT_EQ(Dial<4>::margin<Torus>(), Torus(1u, 8u));
  EXPECT_EQ(Dial<9>::margin<Torus>(), Torus(1u, 18u));
}

TEST(DialIndexTest, IndexOutsideTheDialThrows) {
  EXPECT_THROW(Dial<4>(4), std::out_of_range);
  EXPECT_NO_THROW(Dial<4>(3));
}
