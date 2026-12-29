#include <concepts>
#include <cstddef>
#include <type_traits>

#include "torqus/primitive/modint.hpp"
#include "torqus/primitive/torus.hpp"

#include "torqus/algebra/poly.hpp"
#include "torqus/algebra/vector.hpp"

using namespace torqus;

// The constructors that take a raw buffer or a generator are explicit: a raw
// pointer is owned and freed, so it must not become a Poly or Vector by
// conversion.
namespace container_explicit_contract {

template <typename C>
using Raw = typename C::raw_value_type;

template <typename C>
struct Generator {
  typename C::value_type operator()() const;
};

template <typename C>
struct IndexedGenerator {
  typename C::value_type operator()(std::size_t) const;
};

template <typename C>
constexpr bool explicit_only_from_buffer_and_generators =
    std::constructible_from<C, Raw<C>*> && !std::is_convertible_v<Raw<C>*, C> &&
    std::constructible_from<C, Generator<C>> &&
    !std::is_convertible_v<Generator<C>, C> &&
    std::constructible_from<C, IndexedGenerator<C>> &&
    !std::is_convertible_v<IndexedGenerator<C>, C>;

static_assert(explicit_only_from_buffer_and_generators<Poly<ModTorus<32>, 4>>);
static_assert(explicit_only_from_buffer_and_generators<Poly<ModInt<7>, 4>>);
static_assert(
    explicit_only_from_buffer_and_generators<Vector<ModTorus<32>, 4>>);
static_assert(explicit_only_from_buffer_and_generators<Vector<ModInt<7>, 4>>);

}  // namespace container_explicit_contract
