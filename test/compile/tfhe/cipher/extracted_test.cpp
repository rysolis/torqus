#include <concepts>
#include <cstdint>
#include <utility>

#include "torqus/primitive/torus.hpp"

#include "torqus/cipher/cipher.hpp"
#include "torqus/cryptor/concepts.hpp"
#include "torqus/decryptor.hpp"
#include "torqus/gate/hom_and.hpp"
#include "torqus/params.hpp"

using namespace torqus;

// n == N and one Torus on both sides: the TLWE before the KeySwitch and the
// Cipher after it are then the same TLWE type, but the gate's exec_impl
// hands back an Extracted, which is not a Cipher.
using Torus = ModTorus<32>;
using Lwe = lwe_params<tlwe_core_params<Torus, 8>>;
using Rlwe = rlwe_params<trlwe_core_params<Torus, 8>>;
using Decomp = dcp_params<4, 2>;
using Kst = kst_params<2, 4>;
using And = torqus::gate::HomAnd<Lwe, Rlwe, Decomp>;

static_assert(std::same_as<Extracted<Lwe, Rlwe>::tlwe_type, Cipher<Lwe>>);
static_assert(std::same_as<decltype(And::exec_impl(
                               std::declval<const Cipher<Lwe>&>(),
                               std::declval<const Cipher<Lwe>&>(),
                               std::declval<const And::bootstrap_key_type&>())),
                           Extracted<Lwe, Rlwe>>);

// So it feeds neither a gate nor the Lwe-side Decryptor...
template <typename T>
concept gate_input = requires(const T& ct, const And::bootstrap_key_type& bk) {
  And::exec_impl(ct, ct, bk);
};
static_assert(gate_input<Cipher<Lwe>>);
static_assert(!gate_input<Extracted<Lwe, Rlwe>>);
static_assert(!decryptable_concept<Decryptor<Lwe>, Extracted<Lwe, Rlwe>>);

// ...until key_switch turns it back into a Cipher.
static_assert(
    std::same_as<decltype(key_switch(
                     std::declval<const Extracted<Lwe, Rlwe>&>(),
                     std::declval<const EvalKey<Lwe, Rlwe, Decomp, Kst>&>())),
                 Cipher<Lwe>>);
