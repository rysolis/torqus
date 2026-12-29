#include "torqus/primitive/concept/convertible.hpp"
#include "torqus/primitive/concept/primitive.hpp"
#include "torqus/primitive/modint.hpp"

using namespace torqus;

// ModInt<P> ======================
static_assert(primitive_concept<ModInt<7>>);
static_assert(primitive_concept<ModInt<(1u << 31) - 1>>);

static_assert(!std::convertible_to<ModInt<7>::raw_value_type, ModInt<7>>);
static_assert(
    explicitly_convertible_to_concept<ModInt<7>::raw_value_type, ModInt<7>>);
static_assert(!std::convertible_to<ModInt<(1u << 31) - 1>::raw_value_type,
                                   ModInt<(1u << 31) - 1>>);
static_assert(explicitly_convertible_to_concept<
              ModInt<(1u << 31) - 1>::raw_value_type, ModInt<(1u << 31) - 1>>);
// ==================================
// Any modulus that fits in Word is accepted.
static_assert(primitive_concept<ModInt<0xFFFFFFFFu, uint32_t>>);
static_assert(primitive_concept<ModInt<0xFFFFFFFFFFFFFFFFu, uint64_t>>);

// The default word is the narrowest that holds P.
static_assert(std::same_as<ModInt<7>::raw_value_type, uint32_t>);
static_assert(std::same_as<ModInt<0xFFFFFFFFu>::raw_value_type, uint32_t>);
static_assert(
    std::same_as<ModInt<uint64_t{1} << 32>::raw_value_type, uint64_t>);
