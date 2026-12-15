#include "tfhe/concept/backend.hpp"
#include "tfhe/operation/bootstrap/gate_bootstrap.hpp"
#include "tfhe/operation/bootstrap/primitives/external_product.hpp"
#include "tfhe/params.hpp"

namespace backend_contract_test {

using Torus = ModTorus<16>;
using Lwe = tlwe_core_params<Torus, 4>;
using Rlwe = trlwe_core_params<Torus, 32>;
using Decomp = dcp_params<4, 6>;

struct NotABackend {};

static_assert(external_product_concept<
              tfhe::bootstrap::ExternalProduct<Rlwe, Decomp>, Rlwe, Lwe::n>);
static_assert(!external_product_concept<NotABackend, Rlwe, Lwe::n>);

static_assert(gate_backend_concept<
              tfhe::bootstrap::GateBootstrap<Lwe, Rlwe, Decomp>, Lwe, Rlwe>);
static_assert(!gate_backend_concept<NotABackend, Lwe, Rlwe>);

}  // namespace backend_contract_test
