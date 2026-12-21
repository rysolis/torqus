#include "primitive/concept/convertible.hpp"
#include "primitive/concept/primitive.hpp"
#include "primitive/torus.hpp"

// dbl::Torus ====================
static_assert(!primitive_concept<dbl::Torus>);

static_assert(!std::convertible_to<dbl::Torus::raw_value_type, dbl::Torus>);
static_assert(
    explicitly_convertible_to_concept<dbl::Torus::raw_value_type, dbl::Torus>);

static_assert(explicitly_convertible_to_concept<dbl::Torus, ModTorus<16>>);

static_assert(!std::convertible_to<dbl::Torus::raw_value_type, ModTorus<16>>);
static_assert(!explicitly_convertible_to_concept<dbl::Torus::raw_value_type,
                                                 ModTorus<16>>);
// ==================================

// ModTorus<Q> ======================
static_assert(primitive_concept<ModTorus<16>>);

static_assert(!std::convertible_to<ModTorus<16>::raw_value_type, ModTorus<16>>);
static_assert(explicitly_convertible_to_concept<ModTorus<16>::raw_value_type,
                                                ModTorus<16>>);

static_assert(explicitly_convertible_to_concept<ModTorus<16>, dbl::Torus>);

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
static_assert(std::same_as<uint_for_t<dbl::Torus>, UInt>);
// ==================================
