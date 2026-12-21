#include "primitive/concept/convertible.hpp"
#include "primitive/concept/primitive.hpp"
#include "primitive/uint.hpp"

// UInt ============================
static_assert(primitive_concept<UInt>);

static_assert(!std::convertible_to<UInt::raw_value_type, UInt>);
static_assert(explicitly_convertible_to_concept<UInt::raw_value_type, UInt>);
// ==================================

// BasicUInt<Word> =================
static_assert(primitive_concept<BasicUInt<uint64_t>>);
static_assert(std::same_as<UInt, BasicUInt<torqus_default_word_t>>);

// uint_for_t picks the BasicUInt of a type's own word.
static_assert(
    std::same_as<uint_for_t<BasicUInt<uint32_t>>, BasicUInt<uint32_t>>);
static_assert(
    std::same_as<uint_for_t<BasicUInt<uint64_t>>, BasicUInt<uint64_t>>);
// ==================================
