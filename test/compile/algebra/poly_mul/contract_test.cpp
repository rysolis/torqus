#include <concepts>
#include <cstddef>
#include <cstdint>

#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly.hpp"
#include "torqus/algebra/poly_mul.hpp"

using namespace torqus;

namespace poly_mul_contract_test {

using Torus = ModTorus<16>;
constexpr uint32_t N = 4;

struct ReturnsPoly {
  template <typename T, uint32_t Size>
  static Poly<T, Size> multiply(const Poly<UInt, Size>&, const Poly<T, Size>&);
};

struct ReturnsWrongType {
  template <typename T, uint32_t Size>
  static int multiply(const Poly<UInt, Size>&, const Poly<T, Size>&);
};

struct NoMultiply {};

// A transformed polynomial. The tests only check types, so nothing here is
// ever evaluated.
template <typename T>
struct Spectrum {
  Spectrum& operator+=(const Spectrum&);
};

struct Transforms {
  template <uint32_t Size>
  static Spectrum<UInt> forward(const Poly<UInt, Size>&);
  template <typename T, uint32_t Size>
  static Spectrum<T> forward(const Poly<T, Size>&);
  template <typename T>
  static Spectrum<T> multiply(const Spectrum<UInt>&, const Spectrum<T>&);
  template <typename T>
  static Poly<T, N> inverse(const Spectrum<T>&);
};

// Without inverse, the sum stays a Spectrum and never becomes a Poly.
struct NoInverse {
  template <uint32_t Size>
  static Spectrum<UInt> forward(const Poly<UInt, Size>&);
  template <typename T, uint32_t Size>
  static Spectrum<T> forward(const Poly<T, Size>&);
  template <typename T>
  static Spectrum<T> multiply(const Spectrum<UInt>&, const Spectrum<T>&);
};

// multiply must take the transformed values forward returns.
struct MultipliesCoefficients {
  template <uint32_t Size>
  static Spectrum<UInt> forward(const Poly<UInt, Size>&);
  template <typename T, uint32_t Size>
  static Spectrum<T> forward(const Poly<T, Size>&);
  template <typename T, uint32_t Size>
  static Poly<T, Size> multiply(const Poly<UInt, Size>&, const Poly<T, Size>&);
  template <typename T>
  static Poly<T, N> inverse(const Spectrum<T>&);
};

// A scheme that can sum only up to a limit says so through can_accumulate.
struct Bounded : Transforms {
  template <typename T, uint32_t Size, std::size_t terms,
            std::uint64_t lhs_bound>
  static constexpr bool can_accumulate = terms * lhs_bound <= 64;
};

// SchoolbookPolyMul returns an expression evaluating to Poly<Torus, N>.
static_assert(poly_mul_concept<SchoolbookPolyMul, Torus, N>);
static_assert(poly_mul_concept<ReturnsPoly, Torus, N>);
static_assert(!poly_mul_concept<ReturnsWrongType, Torus, N>);
static_assert(!poly_mul_concept<NoMultiply, Torus, N>);

static_assert(poly_mul_concept<Transforms, Torus, N>);
static_assert(!poly_mul_concept<NoInverse, Torus, N>);
static_assert(!poly_mul_concept<MultipliesCoefficients, Torus, N>);

// Without forward and inverse, poly_mul_traits leaves the polynomials as
// they are and the sum is a Poly.
static_assert(!poly_mul_traits<SchoolbookPolyMul>::transforms<Poly<Torus, N>>);
static_assert(
    std::same_as<poly_mul_traits<SchoolbookPolyMul>::accumulator_type<Torus, N>,
                 Poly<Torus, N>>);
static_assert(
    std::same_as<poly_mul_traits<SchoolbookPolyMul>::transformed_type<Torus, N>,
                 Poly<Torus, N>>);

// With them, the operands and the sum are kept transformed.
static_assert(poly_mul_traits<Transforms>::transforms<Poly<Torus, N>>);
static_assert(
    std::same_as<poly_mul_traits<Transforms>::accumulator_type<Torus, N>,
                 Spectrum<Torus>>);
static_assert(
    std::same_as<poly_mul_traits<Transforms>::transformed_type<Torus, N>,
                 Spectrum<Torus>>);

// Without can_accumulate, any sum is taken to fit.
static_assert(
    poly_mul_traits<SchoolbookPolyMul>::can_accumulate<Torus, N, 1000, 1000>);
static_assert(
    poly_mul_traits<Transforms>::can_accumulate<Torus, N, 1000, 1000>);
static_assert(poly_mul_concept<Bounded, Torus, N>);
static_assert(poly_mul_traits<Bounded>::can_accumulate<Torus, N, 4, 16>);
static_assert(!poly_mul_traits<Bounded>::can_accumulate<Torus, N, 4, 32>);

}  // namespace poly_mul_contract_test
