#include <type_traits>
#include <utility>

#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly.hpp"

#include "torqus/utility/detail/secret_poly.hpp"

using namespace torqus;

using SecretPoly = detail::SecretPoly<UInt, 4>;

// A SecretPoly can't be copied, moved or reassigned, and it isn't a Poly to
// the outside: it can't be sliced into one, nor its buffer swapped out
// through a Poly&.
static_assert(!std::is_copy_constructible_v<SecretPoly>);
static_assert(!std::is_move_constructible_v<SecretPoly>);
static_assert(!std::is_copy_assignable_v<SecretPoly>);
static_assert(!std::is_move_assignable_v<SecretPoly>);
static_assert(!std::is_convertible_v<const SecretPoly&, const Poly<UInt, 4>&>);
static_assert(!std::is_convertible_v<SecretPoly&, Poly<UInt, 4>&>);

// poly() reads it as the Poly it holds.
static_assert(std::is_same_v<decltype(std::declval<const SecretPoly&>().poly()),
                             const Poly<UInt, 4>&>);
