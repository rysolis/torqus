#include "torqus/concept/backend.hpp"
#include "torqus/operation/bootstrap/gate_bootstrap.hpp"
#include "torqus/operation/bootstrap/primitives/external_product.hpp"
#include "torqus/params.hpp"

using namespace torqus;

namespace backend_contract_test {

using Torus = ModTorus<16>;
using Lwe = tlwe_core_params<Torus, 4>;
using Rlwe = trlwe_core_params<Torus, 32>;
using Decomp = dcp_params<4, 6>;

struct NotABackend {};

static_assert(external_product_concept<
              torqus::bootstrap::ExternalProduct<Rlwe, Decomp>, Rlwe, Lwe::n>);
static_assert(!external_product_concept<NotABackend, Rlwe, Lwe::n>);

static_assert(gate_backend_concept<
              torqus::bootstrap::GateBootstrap<Lwe, Rlwe, Decomp>, Lwe, Rlwe>);
static_assert(!gate_backend_concept<NotABackend, Lwe, Rlwe>);

}  // namespace backend_contract_test
