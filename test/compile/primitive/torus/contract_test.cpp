#include "torqus/primitive/concept/convertible.hpp"
#include "torqus/primitive/concept/primitive.hpp"
#include "torqus/primitive/concept/torus.hpp"
#include "torqus/primitive/torus.hpp"

using namespace torqus;

// ModTorus<Q> ======================
static_assert(primitive_concept<ModTorus<16>>);

static_assert(!std::convertible_to<ModTorus<16>::raw_value_type, ModTorus<16>>);
static_assert(explicitly_convertible_to_concept<ModTorus<16>::raw_value_type,
                                                ModTorus<16>>);

static_assert(explicitly_convertible_to_concept<ModTorus<16>, double>);
static_assert(!explicitly_convertible_to_concept<double, ModTorus<16>>);

static_assert(torus_concept<ModTorus<16>>);
static_assert(torus_concept<const ModTorus<64>&>);
static_assert(!torus_concept<uint32_t>);
static_assert(!torus_concept<double>);

// The default word is the narrowest that holds QBit.
static_assert(std::same_as<ModTorus<32>::raw_value_type, uint32_t>);
static_assert(std::same_as<ModTorus<33>::raw_value_type, uint64_t>);
static_assert(std::same_as<ModTorus<64>::raw_value_type, uint64_t>);
// ==================================

// BasicUInt * ModTorus ==============
// A BasicUInt multiplies only a ModTorus of its own word: a 32-bit residue
// is not silently widened to a 64-bit Torus.
template <typename L, typename R>
concept multipliable = requires(L l, R r) { l * r; };

static_assert(multipliable<BasicUInt<uint32_t>, ModTorus<32, uint32_t>>);
static_assert(multipliable<BasicUInt<uint64_t>, ModTorus<64, uint64_t>>);
static_assert(!multipliable<BasicUInt<uint32_t>, ModTorus<64, uint64_t>>);
static_assert(!multipliable<BasicUInt<uint64_t>, ModTorus<32, uint32_t>>);

static_assert(
    std::same_as<uint_for_t<ModTorus<64, uint64_t>>, BasicUInt<uint64_t>>);
static_assert(
    std::same_as<uint_for_t<ModTorus<32, uint32_t>>, BasicUInt<uint32_t>>);
// ==================================
