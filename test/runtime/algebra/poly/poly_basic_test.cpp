#include <gtest/gtest.h>

#include "torqus/primitive/modint.hpp"
#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly.hpp"

using namespace torqus;

namespace poly_basic_test {
using TestContexts = ::testing::Types<UInt, ModTorus<16>, ModInt<32>>;
}

template <typename T>
class PolyBasicTest : public ::testing::Test {};

TYPED_TEST_SUITE(PolyBasicTest, poly_basic_test::TestContexts);

TYPED_TEST(PolyBasicTest, SizeConstructor_InitializesBuffer) {
  using T = TypeParam;

  Poly<T, 4> p;
  EXPECT_EQ(4, p.size());

  for (size_t i = 0; i < p.size(); ++i) {
    EXPECT_EQ(T(0), p[i]);
  }
}

TYPED_TEST(PolyBasicTest, Generator_InitializedBuffer) {
  using T = TypeParam;

  Poly<T, 4> p([]() { return static_cast<T>(1); });
  EXPECT_EQ(4, p.size());

  for (size_t i = 0; i < p.size(); ++i) {
    EXPECT_EQ(T(1), p[i]);
  }
}

TYPED_TEST(PolyBasicTest, RawPointerConstructor_InitializesBuffer) {
  using T = TypeParam;

  typename T::raw_value_type ptr[] = {1, 2, 3, 4};
  Poly<T, 4> p(std::begin(ptr), std::end(ptr));
  EXPECT_EQ(4, p.size());

  for (size_t i = 0; i < p.size(); ++i) {
    EXPECT_EQ(T(ptr[i]), p[i]);
  }
}

TYPED_TEST(PolyBasicTest, InitializerListConstructor_InitializesBuffer) {
  using T = TypeParam;

  Poly<T, 4> p{T(0), T(1), T(2), T(3)};
  EXPECT_EQ(4, p.size());

  for (typename T::raw_value_type i = 0; i < p.size(); ++i) {
    EXPECT_EQ(T(i), p[i]);
  }
}

TYPED_TEST(PolyBasicTest, CopyConstructor_CopiesBuffer) {
  using T = TypeParam;

  Poly<T, 3> src{T(1), T(2), T(3)};

  auto* raw_ptr = src.data();

  Poly<T, 3> dst = src;

  EXPECT_EQ(3, dst.size());

  EXPECT_EQ(T(1), dst[0]);
  EXPECT_EQ(T(2), dst[1]);
  EXPECT_EQ(T(3), dst[2]);

  EXPECT_NE(dst.data(), raw_ptr);
}

TYPED_TEST(PolyBasicTest, CopyAssignOperator_CopiesBuffer) {
  using T = TypeParam;

  Poly<T, 3> src{T(1), T(2), T(3)};

  auto* raw_ptr = src.data();

  Poly<T, 3> dst;
  dst = src;

  EXPECT_EQ(3, dst.size());

  EXPECT_EQ(T(1), dst[0]);
  EXPECT_EQ(T(2), dst[1]);
  EXPECT_EQ(T(3), dst[2]);

  EXPECT_NE(dst.data(), raw_ptr);
}

TYPED_TEST(PolyBasicTest, MoveConstructor_MovesBuffer) {
  using T = TypeParam;

  Poly<T, 3> src{T(1), T(2), T(3)};

  auto* raw_ptr = src.data();

  Poly<T, 3> dst = std::move(src);

  EXPECT_EQ(3, dst.size());

  EXPECT_EQ(T(1), dst[0]);
  EXPECT_EQ(T(2), dst[1]);
  EXPECT_EQ(T(3), dst[2]);

  EXPECT_EQ(dst.data(), raw_ptr);
}

TYPED_TEST(PolyBasicTest, MoveAssignOperator_MovesBuffer) {
  using T = TypeParam;

  Poly<T, 3> src{T(1), T(2), T(3)};

  auto* raw_ptr = src.data();

  Poly<T, 3> dst;
  dst = std::move(src);

  EXPECT_EQ(3, dst.size());

  EXPECT_EQ(T(1), dst[0]);
  EXPECT_EQ(T(2), dst[1]);
  EXPECT_EQ(T(3), dst[2]);

  EXPECT_EQ(dst.data(), raw_ptr);
}

TYPED_TEST(PolyBasicTest, CopyOfMovedFrom_IsZero) {
  using T = TypeParam;

  Poly<T, 3> src{T(1), T(2), T(3)};
  Poly<T, 3> moved = std::move(src);

  // NOLINTBEGIN(bugprone-use-after-move,clang-analyzer-cplusplus.Move)
  Poly<T, 3> copied = src;
  Poly<T, 3> assigned{T(4), T(5), T(6)};
  assigned = src;
  // NOLINTEND(bugprone-use-after-move,clang-analyzer-cplusplus.Move)

  for (size_t i = 0; i < 3; ++i) {
    EXPECT_EQ(T(0), copied[i]);
    EXPECT_EQ(T(0), assigned[i]);
  }
}

TYPED_TEST(PolyBasicTest, MovedFrom_CanBeAssignedTo) {
  using T = TypeParam;

  Poly<T, 3> src{T(1), T(2), T(3)};
  Poly<T, 3> moved = std::move(src);

  src = Poly<T, 3>{T(4), T(5), T(6)};
  EXPECT_EQ(T(4), src[0]);
  EXPECT_EQ(T(5), src[1]);
  EXPECT_EQ(T(6), src[2]);

  const Poly<T, 3> other{T(7), T(8), T(9)};
  Poly<T, 3> moved_again = std::move(src);
  src = other;
  EXPECT_EQ(T(7), src[0]);
  EXPECT_EQ(T(8), src[1]);
  EXPECT_EQ(T(9), src[2]);
}

TYPED_TEST(PolyBasicTest, SubscriptOperator) {
  using T = TypeParam;

  Poly<T, 4> p{T(0), T(1), T(2), T(3)};

  T add = p[0] + p[1];

  EXPECT_EQ(T(0), p[0]);
  EXPECT_EQ(T(1), p[1]);
  EXPECT_EQ(T(1), add);

  if constexpr (std::same_as<T, UInt>) {
    EXPECT_THROW({ p[2] - p[3]; }, std::underflow_error);
  } else {
    T sub = p[2] - p[3];
    EXPECT_EQ(T(2), p[2]);
    if constexpr (std::same_as<T, ModInt<7>>) {
      EXPECT_EQ(T(6), sub);
    } else {
      EXPECT_EQ(T(static_cast<T::raw_value_type>(-1)), sub);
    }
  }
  EXPECT_EQ(T(3), p[3]);

  p[2] = static_cast<T>(p[3]);
  EXPECT_EQ(T(3), p[2]);
  EXPECT_EQ(T(3), p[3]);
}