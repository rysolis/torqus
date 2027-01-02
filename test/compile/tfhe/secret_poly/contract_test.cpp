#include <type_traits>

#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly.hpp"

#include "torqus/utility/detail/secret_poly.hpp"

using namespace torqus;

using Torus = ModTorus<32>;
using SecretPoly = detail::SecretPoly<uint_for_t<Torus>, 4>;

// A SecretPoly can't be copied, moved or reassigned, and it isn't a Poly to
// the outside: it can't be sliced into one, nor its buffer swapped out
// through a Poly&.
static_assert(!std::is_copy_constructible_v<SecretPoly>);
static_assert(!std::is_move_constructible_v<SecretPoly>);
static_assert(!std::is_copy_assignable_v<SecretPoly>);
static_assert(!std::is_move_assignable_v<SecretPoly>);
static_assert(!std::is_convertible_v<const SecretPoly&,
                                     const Poly<uint_for_t<Torus>, 4>&>);
static_assert(!std::is_convertible_v<SecretPoly&, Poly<uint_for_t<Torus>, 4>&>);

// It is read only through products accumulated into a Poly.
template <typename S>
concept accumulates_product =
    requires(const S& s, Poly<Torus, 4>& out, const Poly<Torus, 4>& rhs) {
      s.add_product_to(out, rhs);
      s.sub_product_from(out, rhs);
    };
template <typename S>
concept has_poly = requires(const S& s) { s.poly(); };

static_assert(accumulates_product<SecretPoly>);
static_assert(!has_poly<SecretPoly>);
