#include <concepts>
#include <memory>
#include <type_traits>
#include <utility>

#include "primitive/modint.hpp"
#include "primitive/torus.hpp"
#include "primitive/uint.hpp"

#include "algebra/detail/negacyclic_convolution.hpp"
#include "algebra/poly.hpp"

static_assert(std::ranges::contiguous_range<Poly<UInt, 4>>);
static_assert(std::ranges::contiguous_range<Poly<ModTorus<16>, 4>>);
static_assert(std::ranges::contiguous_range<Poly<ModInt<7>, 4>>);

// Expression overloads accept only expr_tag-derived expressions.
namespace poly_expr_contract {
template <typename L, typename R>
concept plus_assignable = requires(L& l, const R& r) { l += r; };
template <typename L, typename R>
concept minus_assignable = requires(L& l, const R& r) { l -= r; };
template <typename L, typename R>
concept addable = requires(const L& l, const R& r) { l + r; };
template <typename L, typename R>
concept subtractable = requires(const L& l, const R& r) { l - r; };

using P = Poly<ModTorus<16>, 4>;
using ConvExpr = NegacyclicConvolutionExpr<Poly<UInt, 4>, P>;

static_assert(std::constructible_from<P, const ConvExpr&>);
static_assert(std::is_assignable_v<P&, const ConvExpr&>);
static_assert(plus_assignable<P, ConvExpr>);
static_assert(minus_assignable<P, ConvExpr>);
static_assert(addable<P, ConvExpr>);
static_assert(subtractable<P, ConvExpr>);

static_assert(!std::constructible_from<P, int>);
static_assert(!std::is_assignable_v<P&, int>);
static_assert(!plus_assignable<P, int>);
static_assert(!minus_assignable<P, int>);
static_assert(!addable<P, int>);
static_assert(!subtractable<P, int>);
}  // namespace poly_expr_contract
