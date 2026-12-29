#include "torqus/concept/tfhe.hpp"
#include "torqus/params.hpp"

using namespace torqus;

namespace tfhe_concept_contract_test {

// A gadget base is a power of two, at least 2.
static_assert(decompose_concept<dcp_params<2, 4>>);
static_assert(decompose_concept<dcp_params<32, 4>>);
static_assert(!decompose_concept<dcp_params<0, 4>>);
static_assert(!decompose_concept<dcp_params<1, 4>>);
static_assert(!decompose_concept<dcp_params<10, 4>>);

static_assert(kst_concept<kst_params<2, 4>>);
static_assert(kst_concept<kst_params<8, 5>>);
static_assert(!kst_concept<kst_params<0, 5>>);
static_assert(!kst_concept<kst_params<1, 5>>);
static_assert(!kst_concept<kst_params<6, 5>>);

}  // namespace tfhe_concept_contract_test
