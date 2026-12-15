#include "primitive/torus.hpp"
#include "primitive/uint.hpp"

#include "algebra/poly.hpp"
#include "algebra/poly_mul.hpp"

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

// SchoolbookPolyMul returns an expression evaluating to Poly<Torus, N>.
static_assert(poly_mul_concept<SchoolbookPolyMul, Torus, N>);
static_assert(poly_mul_concept<ReturnsPoly, Torus, N>);
static_assert(!poly_mul_concept<ReturnsWrongType, Torus, N>);
static_assert(!poly_mul_concept<NoMultiply, Torus, N>);

}  // namespace poly_mul_contract_test
