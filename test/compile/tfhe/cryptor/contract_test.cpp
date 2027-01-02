#include <random>

#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly.hpp"

#include "torqus/cryptor.hpp"
#include "torqus/cryptor/traits.hpp"
#include "torqus/decryptor.hpp"
#include "torqus/encryptor.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"

using namespace torqus;

using Engine = std::mt19937;

// TLWE: Cryptor<Params, Engine> for a tlwe_concept Params encrypts a bare
// Torus value into a TLWE ciphertext of that Params' own dimension, and
// Decryptor<Params> decrypts it back.
using TlweParams =
    lwe_params<tlwe_core_params<ModTorus<16>, 4>, noise_params<11>>;
static_assert(
    std::same_as<ciphertext_t<Cryptor<TlweParams, Engine>, ModTorus<16>>,
                 TLWE<ModTorus<16>, 4>>);
static_assert(
    std::same_as<plaintext_t<Decryptor<TlweParams>, TLWE<ModTorus<16>, 4>>,
                 ModTorus<16>>);

// TRLWE: Cryptor<Params, Engine> for a trlwe_concept Params encrypts a Poly
// of Torus values into a TRLWE ciphertext of that Params' own ring
// dimension.
using TrlweParams =
    rlwe_params<trlwe_core_params<ModTorus<16>, 4>, noise_params<11>>;
static_assert(std::same_as<
              ciphertext_t<Cryptor<TrlweParams, Engine>, Poly<ModTorus<16>, 4>>,
              TRLWE<ModTorus<16>, 4>>);
static_assert(
    std::same_as<plaintext_t<Decryptor<TrlweParams>, TRLWE<ModTorus<16>, 4>>,
                 Poly<ModTorus<16>, 4>>);

// TRGSW: the same trlwe_concept Params, when also decompose_concept
// (bundled via ParamsPack), instead encrypts a Poly<UInt> message into a
// TRGSW ciphertext -- the same Cryptor<Params, Engine> dispatches to a
// different ciphertext_t depending on the Plaintext handed to encrypt().
using TrgswParams = ParamsPack<TrlweParams, dcp_params<4, 3>>;
static_assert(
    std::same_as<ciphertext_t<Cryptor<TrgswParams, Engine>, Poly<UInt, 4>>,
                 TRGSW<ModTorus<16>, 4, 3>>);

// encryptable_concept/decryptable_concept correctly reject unsupported
// combinations instead of forcing a hard error.
static_assert(
    !encryptable_concept<Cryptor<TlweParams, Engine>, Poly<ModTorus<16>, 4>>);
static_assert(
    !decryptable_concept<Decryptor<TlweParams>, TRLWE<ModTorus<16>, 4>>);

// Encryptor over a SecretKey supports the same generic ciphertext_t, since
// its encrypt() adds only optional noise tracking on top of Cryptor's.
static_assert(
    std::same_as<
        ciphertext_t<Encryptor<SecretKey<TlweParams>, Engine>, ModTorus<16>>,
        TLWE<ModTorus<16>, 4>>);

// An Encryptor over a PublicKey encrypts into the PublicKey's own
// ciphertext shape.
static_assert(std::same_as<
              ciphertext_t<
                  Encryptor<PublicKey<TLWE<ModTorus<16>, 4>,
                                      min_public_key_samples<ModTorus<16>, 4>>,
                            Engine>,
                  ModTorus<16>>,
              TLWE<ModTorus<16>, 4>>);

// A key is data only: it neither encrypts nor decrypts by itself.
static_assert(!encryptable_concept<SecretKey<TlweParams>, ModTorus<16>>);
static_assert(
    !decryptable_concept<SecretKey<TlweParams>, TLWE<ModTorus<16>, 4>>);

// Encryption needs params that set their noise (noise_concept): without
// noise_params, encrypt() fails to compile.
static_assert(noise_concept<TlweParams>);
static_assert(!noise_concept<lwe_params<tlwe_core_params<ModTorus<16>, 4>>>);
