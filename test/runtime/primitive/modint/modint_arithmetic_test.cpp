#include <gtest/gtest.h>

#include <limits>

#include "torqus/primitive/modint.hpp"

using namespace torqus;

namespace modint_arithmetic_test {
struct Ctx1 {
  using modint_type = ModInt<7>;
};
struct Ctx2 {
  using modint_type = ModInt<12289>;
};

// Largest modulus whose operator+= needs no carry check.
template <typename Word>
struct NoCarryCtx {
  using modint_type = ModInt<(std::numeric_limits<Word>::max() >> 1) + 1, Word>;
};
// Largest prime below 2^32, or the Goldilocks prime 2^64 - 2^32 + 1.
template <typename Word>
struct PrimeCtx {
  using modint_type =
      ModInt<sizeof(Word) == 8 ? 0xFFFFFFFF00000001u : 4294967291u, Word>;
};
template <typename Word>
struct WordMaxCtx {
  using modint_type = ModInt<std::numeric_limits<Word>::max(), Word>;
};

using TestContexts =
    ::testing::Types<Ctx1, Ctx2, NoCarryCtx<uint32_t>, NoCarryCtx<uint64_t>,
                     PrimeCtx<uint32_t>, PrimeCtx<uint64_t>,
                     WordMaxCtx<uint32_t>, WordMaxCtx<uint64_t>>;
}  // namespace modint_arithmetic_test

template <typename Ctx>
class ModIntArithmeticTest : public ::testing::Test {
 protected:
  using Zp = typename Ctx::modint_type;

  struct TestCase {
    Zp lhs;
    Zp rhs;
  };

  [[nodiscard]] std::vector<TestCase> cases() {
    return {
        {Zp(1), Zp(2)},
        {Zp(Zp::raw_max()), Zp(1)},
        {Zp(0), Zp(Zp::raw_max())},
        {Zp(Zp::raw_max()), Zp(Zp::raw_max())},
    };
  }
};

TYPED_TEST_SUITE(ModIntArithmeticTest, modint_arithmetic_test::TestContexts);

TYPED_TEST(ModIntArithmeticTest, Addition) {
  using Zp = typename TypeParam::modint_type;
  for (const auto& tc : this->cases()) {
    Zp lhs = tc.lhs;
    Zp rhs = tc.rhs;

    Zp res = lhs + rhs;

    // Written so that no intermediate exceeds the modulus.
    Zp ref = [&lhs, &rhs]() {
      const auto a = lhs.value();
      const auto b = rhs.value();
      return Zp(a >= Zp::mod - b ? a - (Zp::mod - b) : a + b);
    }();

    EXPECT_EQ(static_cast<typename Zp::raw_value_type>(ref),
              static_cast<typename Zp::raw_value_type>(res));
  }
}

TYPED_TEST(ModIntArithmeticTest, Subtraction) {
  using Zp = typename TypeParam::modint_type;
  for (const auto& tc : this->cases()) {
    Zp lhs = tc.lhs;
    Zp rhs = tc.rhs;

    Zp res = lhs - rhs;

    Zp ref = [&lhs, &rhs]() {
      if (lhs.value() < rhs.value()) {
        return Zp(Zp::mod - (static_cast<typename Zp::raw_value_type>(rhs) -
                             static_cast<typename Zp::raw_value_type>(lhs)));
      } else {
        return Zp(static_cast<typename Zp::raw_value_type>(lhs) -
                  static_cast<typename Zp::raw_value_type>(rhs));
      }
    }();

    EXPECT_EQ(static_cast<typename Zp::raw_value_type>(ref),
              static_cast<typename Zp::raw_value_type>(res));
  }
}

// p - 1 squared overflows Word, so the product must be reduced in a wider
// type to get (p - 1)^2 = 1 mod p.
TEST(ModIntMultiplicationTest, UIntTimesModIntNegativeOneSquared) {
  using Zp = ModInt<998244353>;
  EXPECT_EQ(1u, (UInt(998244352u) * Zp(998244352u)).value());
}

TEST(ModIntMultiplicationTest, UIntTimesModIntMatchesWideReference) {
  using Zp = ModInt<12289>;
  for (uint32_t a : {0u, 1u, 12288u, 70000u}) {
    for (uint32_t b : {0u, 1u, 6144u, 12288u}) {
      const auto expected =
          static_cast<uint32_t>(static_cast<uint64_t>(a) * b % Zp::mod);
      EXPECT_EQ(expected, (UInt(a) * Zp(b)).value());
    }
  }
}

TEST(ModIntMultiplicationTest, UIntTimesModInt64BitWord) {
  using Zp = ModInt<(uint64_t{1} << 62) - 57, uint64_t>;
  const UInt a(UInt::raw_max());
  const uint64_t a_mod = uint64_t{UInt::raw_max()} % Zp::mod;
  // a * (p - 1) = -a mod p
  EXPECT_EQ((Zp::mod - a_mod) % Zp::mod, (a * Zp(Zp::mod - 1)).value());
}

template <typename Word>
class ModIntConstructionTest : public ::testing::Test {};

using ConstructionWords = ::testing::Types<uint32_t, uint64_t>;
TYPED_TEST_SUITE(ModIntConstructionTest, ConstructionWords);

TYPED_TEST(ModIntConstructionTest, NegativeRawIsReducedToItsResidue) {
  using Zp = ModInt<7, TypeParam>;
  EXPECT_EQ(6u, Zp(-1).value());
  EXPECT_EQ(0u, Zp(-7).value());
  EXPECT_EQ(6u, Zp(int64_t{-8}).value());
  // -2^31 = -(7 * 306783378 + 2)
  EXPECT_EQ(5u, Zp(std::numeric_limits<int32_t>::min()).value());
  // -2^63 = -(7 * 1317624576693539401 + 1)
  EXPECT_EQ(6u, Zp(std::numeric_limits<int64_t>::min()).value());
}

TYPED_TEST(ModIntConstructionTest, RawWiderThanWordIsReducedBeforeNarrowing) {
  using Zp = ModInt<7, TypeParam>;
  // 2^32 = 7 * 613566756 + 4
  EXPECT_EQ(4u, Zp(uint64_t{1} << 32).value());
}

TYPED_TEST(ModIntConstructionTest, NegativeRawWrapsWhenModIsZero) {
  using Zp = ModInt<0, TypeParam>;
  EXPECT_EQ(std::numeric_limits<TypeParam>::max(), Zp(-1).value());
}

TYPED_TEST(ModIntConstructionTest, DefaultConstructedIsZero) {
  EXPECT_EQ(0u, (ModInt<7, TypeParam>().value()));
  EXPECT_EQ(0u, (ModInt<0, TypeParam>().value()));
}
