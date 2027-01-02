// Copyright 2027 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#include "torqus/utility/detail/secret_buffer.hpp"
#include <gtest/gtest.h>

#include <cstdint>
#include <stdexcept>

#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly.hpp"

using namespace torqus;

namespace {

using SecretPoly = Poly<UInt, 8>;

SecretPoly filled_with_ones() {
  SecretPoly p;
  for (uint32_t i = 0; i < SecretPoly::size(); ++i) {
    p[i] = UInt(1u);
  }
  return p;
}

bool all_zero(const SecretPoly& p) {
  for (uint32_t i = 0; i < SecretPoly::size(); ++i) {
    if (p.data()[i] != 0) {
      return false;
    }
  }
  return true;
}

}  // namespace

// WipeOnExit zeroes the container when its scope ends, before the
// container itself goes away.
TEST(WipeOnExitTest, WipesAtTheEndOfItsScope) {
  SecretPoly p = filled_with_ones();
  {
    const detail::WipeOnExit wipe_p(p);
    EXPECT_FALSE(all_zero(p));
  }
  EXPECT_TRUE(all_zero(p));
}

// It also wipes when the scope is left by an exception.
TEST(WipeOnExitTest, WipesWhenAnExceptionLeavesItsScope) {
  SecretPoly p = filled_with_ones();
  EXPECT_THROW(
      {
        const detail::WipeOnExit wipe_p(p);
        throw std::runtime_error("leave the scope");
      },
      std::runtime_error);
  EXPECT_TRUE(all_zero(p));
}
