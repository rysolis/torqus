#include <random>
#include <type_traits>

#include "torqus/primitive/torus.hpp"

#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/utility/random_generator.hpp"

using namespace torqus;

// A SecretKey always holds a secret: it is made from an Engine, a saved
// secret, or another SecretKey of the same length, never empty.
namespace secret_key_contract {

using Lwe = lwe_params<tlwe_core_params<ModTorus<32>, 4>>;
using Rlwe = rlwe_params<trlwe_core_params<ModTorus<32>, 4>>;

static_assert(!std::is_default_constructible_v<SecretKey<Lwe>>);
static_assert(!std::is_default_constructible_v<SecretKey<Rlwe>>);

static_assert(std::is_constructible_v<SecretKey<Lwe>, std::mt19937&>);
static_assert(std::is_constructible_v<SecretKey<Lwe>, ChaCha20Engine&>);
static_assert(std::is_constructible_v<SecretKey<Lwe>, SecretHolder<4>>);
static_assert(std::is_constructible_v<SecretKey<Lwe>, const SecretKey<Rlwe>&>);
static_assert(std::is_copy_constructible_v<SecretKey<Lwe>>);
static_assert(std::is_move_constructible_v<SecretKey<Lwe>>);

}  // namespace secret_key_contract
