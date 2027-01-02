#include "torqus/utility/detail/secret_buffer.hpp"
#include <gtest/gtest.h>

#include <array>
#include <cstdint>

using namespace torqus;

// wipe zeroes exactly the count elements it is given.
TEST(WipeTest, ZeroesTheGivenElements) {
  std::array<uint32_t, 4> values{1, 2, 3, 4};
  detail::wipe(values.data(), 3);
  EXPECT_EQ(values, (std::array<uint32_t, 4>{0, 0, 0, 4}));
}
