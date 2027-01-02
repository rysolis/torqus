#include <memory>
#include <random>
#include <type_traits>
#include <utility>

#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/utility/random_generator.hpp"

using namespace torqus;

// A SecretKey holds a secret unless moved from: it is made from an Engine,
// from the buffer of a saved secret (serialize::read_secret), or by as() from
// another SecretKey of the same length, and cannot be default-constructed.
namespace secret_key_contract {

using Lwe = lwe_params<tlwe_core_params<ModTorus<32>, 4>>;
using Rlwe = rlwe_params<trlwe_core_params<ModTorus<32>, 4>>;
using Lwe8 = lwe_params<tlwe_core_params<ModTorus<32>, 8>>;

template <typename To, typename From>
concept convertible_by_as =
    requires(const SecretKey<From>& key) { key.template as<To>(); };

static_assert(!std::is_default_constructible_v<SecretKey<Lwe>>);
static_assert(!std::is_default_constructible_v<SecretKey<Rlwe>>);

static_assert(std::is_constructible_v<SecretKey<Lwe>, std::mt19937&>);
static_assert(std::is_constructible_v<SecretKey<Lwe>, ChaCha20Engine&>);
static_assert(std::is_constructible_v<SecretKey<Lwe>, detail::SecretBuffer<4>>);
static_assert(
    !std::is_constructible_v<SecretKey<Lwe>, detail::SecretBuffer<8>>);
static_assert(!std::is_constructible_v<SecretKey<Lwe>, const SecretKey<Rlwe>&>);
static_assert(convertible_by_as<Lwe, Rlwe>);
static_assert(convertible_by_as<Rlwe, Lwe>);
static_assert(!convertible_by_as<Lwe8, Rlwe>);
static_assert(std::is_copy_constructible_v<SecretKey<Lwe>>);
static_assert(std::is_move_constructible_v<SecretKey<Lwe>>);

// What the key hands out reads the secret but cannot change it.
static_assert(std::is_same_v<
              decltype(std::declval<const SecretKey<Lwe>&>().buffer().shared()),
              const std::shared_ptr<const UInt::raw_value_type[]>&>);

}  // namespace secret_key_contract
