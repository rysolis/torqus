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

// Its coefficients aren't reachable through Poly's accessors.
template <typename S>
concept exposes_coefficients = requires(const S& s) {
  s.data();
} || requires(const S& s) { s[0]; } || requires(const S& s) { s.begin(); };

static_assert(exposes_coefficients<Poly<uint_for_t<Torus>, 4>>);
static_assert(!exposes_coefficients<SecretPoly>);

// s * rhs is added to and taken from a Poly with += and -=.
template <typename S>
concept accumulates_product =
    requires(const S& s, Poly<Torus, 4>& out, const Poly<Torus, 4>& rhs) {
      out += s * rhs;
      out -= s * rhs;
    };

static_assert(accumulates_product<SecretPoly>);
