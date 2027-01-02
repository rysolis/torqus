<div align="center">

<h1>torqus</h1>

[![CI](https://github.com/rysolis/torqus/actions/workflows/ci.yml/badge.svg)](https://github.com/rysolis/torqus/actions/workflows/ci.yml)
[![Lint](https://github.com/rysolis/torqus/actions/workflows/lint.yml/badge.svg)](https://github.com/rysolis/torqus/actions/workflows/lint.yml)
[![codecov](https://codecov.io/gh/rysolis/torqus/branch/main/graph/badge.svg)](https://codecov.io/gh/rysolis/torqus)
[![License: Apache 2.0](https://img.shields.io/badge/license-Apache--2.0-blue)](LICENSE)
[![Release](https://img.shields.io/github/v/release/rysolis/torqus)](https://github.com/rysolis/torqus/releases)
[![C++20](https://img.shields.io/badge/C%2B%2B-20-blue.svg)](CMakeLists.txt)

**torqus** (pronounced "torks" -- torque + Torus) is a C++20,
header-only TFHE library: encrypt bits, evaluate boolean gates on them
with bootstrapping, and decrypt the result.

</div>

Types follow the TFHE paper's notation (`TLWE`/`TRLWE`/`TRGSW`, `n`/`N`,
`alpha`, ...), so the code reads alongside the paper, and every parameter is
a compile-time template argument you choose.

## Contents

- [Supported operations](#supported-operations)
- [Getting started](#getting-started)
- [Using torqus in your application](#using-torqus-in-your-application)
- [Parameters and noise](#parameters-and-noise)
- [Build options](#build-options)
- [API stability](#api-stability)
- [Security status](#security-status)
- [Formal verification](#formal-verification)
- [Package managers](#package-managers)
- [Developing torqus](DEVELOPING.md)
- [References](#references)
- [Citing torqus](#citing-torqus)
- [Acknowledgments](#acknowledgments)

## Supported operations

What an application uses, all in namespace `torqus`:

| What | API | Header |
| --- | --- | --- |
| Key generation | `generate_keys` → `SecretKey` + `EvalKey`; `generate_public_key` → `PublicKey` | [`torqus/key_generation.hpp`](include/torqus/key_generation.hpp) |
| Encryption | `Encryptor` (under a `SecretKey` or a `PublicKey`), `Decryptor` (under a `SecretKey`) | [`torqus/encryptor.hpp`](include/torqus/encryptor.hpp), [`torqus/decryptor.hpp`](include/torqus/decryptor.hpp) |
| Plaintexts | `Dial<R>`: a value at one of `R` ticks on the torus; a bit is a `Dial<4>` (tick 1 = true) | [`torqus/cipher.hpp`](include/torqus/cipher.hpp) |
| Boolean gates | `Evaluator::hom_and`, `hom_or`, `hom_xor`, `hom_and_not` | [`torqus/evaluator.hpp`](include/torqus/evaluator.hpp) |
| Circuits | `Evaluator::binary_expansion<H>` (one-hot decoding of ⌈log₂H⌉ bits: `bits[0]` is the ones bit of the slot number), `Evaluator::reslot<In, Out>` (moves a value from a `Dial<In>` to a `Dial<Out>`) | [`torqus/evaluator.hpp`](include/torqus/evaluator.hpp) |
| Serialization | ciphertexts and keys to bytes and streams | [`torqus/serialize.hpp`](include/torqus/serialize.hpp) |

Every gate bootstraps, so its output has fresh noise and gates chain to any
depth. Each gate takes Lwe-shaped ciphertexts (`Cipher<Lwe>`) and returns
one.

The building blocks underneath can be used too, for research or for your own
gates: `TLWE`/`TRLWE`/`TRGSW`, `Add`/`Sub`/`KeySwitch`/`SampleExtract`,
`ExternalProduct`/`CMux`/`BlindRotate`/`GateBootstrap`, and the gates' own
`exec`/`exec_impl` ([`torqus/operation.hpp`](include/torqus/operation.hpp),
[`torqus/gate.hpp`](include/torqus/gate.hpp)). The polynomial multiplication and
the bootstrap backend can be swapped at compile time. These are not covered by
the [API stability](#api-stability) promise.

## Getting started

torqus is built and tested on Linux (x86-64 with GCC and Clang, ARM64 with
GCC) and macOS (ARM64 with Apple Clang). It needs GCC 13, Clang 18 or Apple
Clang 21, or a later version; CI builds and tests with these minimum versions.
Windows is not supported: MSVC has no `unsigned __int128`, which `ModInt` uses.

torqus is header-only. Put `include/` on the include path:

```bash
git clone https://github.com/rysolis/torqus.git
c++ -std=c++20 -O3 -Itorqus/include your_program.cpp -o your_program
```

or pull it into a CMake project:

```cmake
include(FetchContent)
FetchContent_Declare(torqus
  GIT_REPOSITORY https://github.com/rysolis/torqus.git
  GIT_TAG main)  # pin a release tag or commit for reproducible builds
FetchContent_MakeAvailable(torqus)

target_link_libraries(your_target PRIVATE torqus::torqus)
```

`add_subdirectory(path/to/torqus)` works the same for a submodule. torqus's
own tests are not built in your project.

A complete program, computing `(true AND false) AND true` on encrypted bits:

```cpp
#include <cstdint>
#include <utility>

#include "torqus/primitive.hpp"

#include "torqus/cipher.hpp"
#include "torqus/decryptor.hpp"
#include "torqus/encryptor.hpp"
#include "torqus/evaluator.hpp"
#include "torqus/key_generation.hpp"
#include "torqus/params.hpp"
#include "torqus/utility/random_generator.hpp"

using namespace torqus;

// About 132 bits of security (see "Parameters and noise").
using Torus = ModTorus<32>;
using Lwe = lwe_params<tlwe_core_params<Torus, 750>, noise_params<16>>;
using Rlwe = rlwe_params<trlwe_core_params<Torus, 1024>, noise_params<23>>;
using Decomp = dcp_params<32, 4>;
using Kst = kst_params<8, 4>;
using Ciphertext = Cipher<Lwe>;

int main() {
  SecureRandomEngine eng;
  auto [secret_key, eval_key] = generate_keys<Lwe, Rlwe, Decomp, Kst>(eng);
  Encryptor encryptor(secret_key, eng);
  Decryptor decryptor(secret_key);
  Evaluator evaluator(std::move(eval_key));

  const Dial<4> one(true);
  const Dial<4> zero(false);
  Ciphertext a_ct = encryptor.encrypt(one);
  Ciphertext b_ct = encryptor.encrypt(zero);
  Ciphertext c_ct = encryptor.encrypt(one);

  Ciphertext ab_ct = evaluator.hom_and(a_ct, b_ct);
  Ciphertext abc_ct = evaluator.hom_and(ab_ct, c_ct);

  // (true AND false) AND true = false, tick 0
  uint32_t result = Dial<4>(decryptor.decrypt(abc_ct)).index();
  return result == 0 ? 0 : 1;
}
```

## Using torqus in your application

**Keys.** `generate_keys` returns two keys. The `SecretKey` encrypts and
decrypts; keep it with the data owner. The `EvalKey` (bootstrap key and
key-switching key) holds no secret: give it to whoever runs the computation.
An `Evaluator` holds the `EvalKey` through a `shared_ptr`, so several
`Evaluator`s or threads can share one, and `set_eval_key` replaces it.

**Splitting client and server.** Serialize the `EvalKey`'s two keys and the
ciphertexts, send them, and evaluate on the other side:

```cpp
#include "torqus/serialize.hpp"

// client
serialize::write(os, eval_key.bootstrap_key());
serialize::write(os, eval_key.key_switch_key());
std::vector<std::byte> wire = serialize::to_bytes(a_ct);

// server
using Key = EvalKey<Lwe, Rlwe, Decomp, Kst>;
auto bk = serialize::read<Key::bootstrap_key_type>(is);
auto ksk = serialize::read<Key::key_switch_key_type>(is);
Evaluator evaluator(Key(std::move(bk), std::move(ksk)));
auto a = serialize::from_bytes<Ciphertext>(wire);
```

The wire format is documented on the
[Serialization Format wiki page](https://github.com/rysolis/torqus/wiki/Serialization-Format).
**Public key.** A `PublicKey` lets a third party encrypt without the secret
key. It holds `PkSamples` encryptions of zero under the `SecretKey`, and
encrypting adds a uniformly chosen subset of them to the message. Its
security argument needs at least `min_public_key_samples<Torus, Lwe::n>`,
(n + 1) log₂q + 256, samples: 24,288 for the parameters above, a key of about
73 MB. `generate_public_key` and `Encryptor` reject fewer at compile time.

```cpp
auto pk = generate_public_key<min_public_key_samples<Torus, Lwe::n>>(
    secret_key, eng);
Encryptor public_encryptor(std::move(pk), eng);
Ciphertext ct = public_encryptor.encrypt(Dial<4>(true));
```

The `Encryptor` holds the key through a `shared_ptr`, as an `Evaluator`
holds the `EvalKey`, so copies of an `Encryptor` share one key. To share one
key between `Encryptor`s built separately, such as one per thread with its
own engine, make it with `std::make_shared<const PublicKey<...>>` and pass
that `shared_ptr`.

Its ciphertexts carry an error of variance (PkSamples / 2) alpha²
(`public_key_encryption_variance`, part of the noise analysis outside
[API stability](#api-stability)); with the parameters above, a gate on two
of them fails with probability about 2⁻²²⁸.

**Reading results.** `Decryptor::decrypt` returns the raw torus value, which
still carries noise; read it through the `Dial` it was encrypted on
(`Dial<4>(value).index()`), and share only that tick. The noise reveals
information about the secret key (see the
[Dial wiki page](https://github.com/rysolis/torqus/wiki/Dial),
[日本語](https://github.com/rysolis/torqus/wiki/Dial-ja)).

**Randomness.** Key generation and `Encryptor` take a random engine. Use
`SecureRandomEngine` (ChaCha20 keyed from the OS CSPRNG). The tests use
`RandomGenerator<std::mt19937>` for reproducible seeds; `std::mt19937` is
not cryptographically secure.

**Performance.** A gate costs one bootstrap. The polynomial multiplication
is the schoolbook O(N²) one today; it can be replaced with an NTT/FFT
implementation of your own (see `poly_mul_traits` in
[`torqus/algebra/poly_mul.hpp`](include/torqus/algebra/poly_mul.hpp)). torqus allocates a
buffer per polynomial, so linking a fast allocator such as
[mimalloc](https://github.com/microsoft/mimalloc) into your executable (not
into a shared library) helps noticeably.

## Parameters and noise

torqus ships no fixed parameter set: `n`, `N`, `alpha`, the decomposition
(`Bg`, `l`) and the key-switching decomposition (`K`, `t`) are template
arguments. Encryption and key generation do not compile for an
`lwe_params` or `rlwe_params` without `noise_params`. To debug with exact
ciphertexts, mix in a type of your own holding
`static constexpr double alpha = 0.0;` in its place; those ciphertexts give
no security.

Security estimates from
[lattice-estimator](https://github.com/malb/lattice-estimator), in bits
(the cheapest attack's cost, log₂ rop):

| Set | Lwe n, alpha | Rlwe N, alpha | Bg, l | K, t | Lwe bits | Rlwe bits | AND failure |
| --- | --- | --- | --- | --- | --- | --- | --- |
| The example above | 750, 2⁻¹⁶ | 1024, 2⁻²³ | 32, 4 | 8, 4 | ≈132 | 131.5 | 2⁻⁷⁸ |
| Reference TFHE implementation | 630, 2⁻¹⁵ | 1024, 2⁻²⁵ | 16, 7 | 2, 11 | 118.3 | 122.0 | 2⁻⁶⁶ |

The reference implementation calls its set 128-bit, from estimates of
2016-2020; today's estimator puts it below 128 bits. The example's set
needs about 0.68 times as many polynomial multiplications per gate
(smaller `l`), and a larger key-switching key (K=8).

Estimation conditions: lattice-estimator `6876cd0` (2026-12-17),
`LWE.estimate` with its default (MATZOV) cost model, excluding arora-gb
and bkw; secret coefficients uniform in {0, 1}, as torqus generates them;
q = 2³²; error standard deviation alpha · q; Rlwe estimated as LWE of
dimension N.

`steady_state_gate_log2_failure_probability<Gate, Kst>()`
([`variance_noise.hpp`](include/torqus/utility/analysis/variance_noise.hpp))
gives a gate's decryption failure probability from the parameters alone
(the AND failure column above). Whether that is low enough is your
call. It takes the gate's type, such as `gate::HomAnd<Lwe, Rlwe, Decomp>`,
and like the rest of the noise analysis is outside
[API stability](#api-stability). The formulas, measured noise, and a
histogram tool are on the
[Bootstrap Noise Bounds wiki page](https://github.com/rysolis/torqus/wiki/Bootstrap-Noise-Bounds)
([日本語](https://github.com/rysolis/torqus/wiki/Bootstrap-Noise-Bounds-ja)).

## Build options

torqus sets no optimization or debug flags; build it like the rest of your
project. Define this before including any header (or pass the CMake option),
the same in every translation unit of a program:

| Macro / CMake option | Effect |
| --- | --- |
| `TORQUS_DISABLE_SIMD` / `-DTORQUS_ENABLE_SIMD=OFF` | turn off the ARM NEON add/sub path |

The core needs only a C++20 compiler. Boost is needed only for the
worst-case noise bounds of `torqus/utility/analysis/noise.hpp`.

## API stability

From v1.0.0, torqus follows [semantic versioning](https://semver.org/): a
minor or patch release does not break code that uses only the following.

| What | Header |
| --- | --- |
| `generate_keys` and the `Keys` it returns (its members `secret_key` and `eval_key`, in that order), `generate_public_key` | `torqus/key_generation.hpp` |
| `SecretKey`, `EvalKey`, `PublicKey`, `min_public_key_samples` | `torqus/secret_key.hpp`, `torqus/key.hpp` |
| `Encryptor`, `Decryptor`, `Evaluator` | `torqus/encryptor.hpp`, `torqus/decryptor.hpp`, `torqus/evaluator.hpp` |
| `Dial`, `Cipher` (see below) | `torqus/cipher.hpp` |
| `ModTorus<QBit>` as the Torus of the parameter types, and its values that `Decryptor` returns, read through `Dial` | `torqus/primitive.hpp` |
| The parameter types (`lwe_params`, `rlwe_params`, `tlwe_core_params`, `trlwe_core_params`, `noise_params`, `dcp_params`, `kst_params`), and a type of your own holding `static constexpr double alpha` mixed in place of `noise_params` | `torqus/params.hpp` |
| The `serialize` functions, and the bytes they write | `torqus/serialize.hpp` |
| `SecureRandomEngine` | `torqus/utility/random_generator.hpp` |
| The macro and CMake option in [Build options](#build-options) | |
| The CMake target `torqus::torqus` | |

For `Cipher<Lwe>`, what is covered is copying, moving and
default-constructing it, and passing it to `serialize`, `Evaluator` and
`Decryptor`; not the type it names or that type's members.

Everything else may change in a minor release, in particular:

- the operations and the gates' `exec`/`exec_impl` (`torqus/operation/`,
  `torqus/gate/`) and the ciphertext types underneath `Cipher`
- the internals of `torqus/algebra/`, and the rest of `torqus/primitive/`,
  such as `ModTorus`'s arithmetic
- `SecretKey::buffer()` and `SecretKey`'s constructor from a buffer, which
  torqus's own code uses
- the noise analysis in `torqus/utility/analysis/`
- the contract for swapping in another polynomial multiplication or bootstrap
  backend
- anything in a namespace named `detail`

The [release notes](https://github.com/rysolis/torqus/releases) list the
changes in each release and how to migrate across a breaking one. The bytes
`serialize` writes follow the same rule; see
[Serialization Format](https://github.com/rysolis/torqus/wiki/Serialization-Format#compatibility-across-versions).

## Security status

torqus has **not** had an independent security audit, and has not been
reviewed for timing side channels (see [SECURITY.md](SECURITY.md#side-channels)).
Secret keys are zeroed on release and, where possible, locked out of swap.
Treat it accordingly before relying on it for anything security-critical.

## Formal verification

[`proofs/lean/`](proofs/lean) holds Lean 4 proofs, checked in CI, that each
operation up to the boolean gates computes what it should, with its error
bounded as `VarianceNoisePolicy` computes. The proofs are about Lean models
of the C++, and nothing else in torqus is formally verified;
[`proofs/lean/README.md`](proofs/lean/README.md) lists what is proved and
what it assumes.

## Package managers

Packaging is in progress and not published yet.

- **Conan**: [`conanfile.py`](conanfile.py) builds a local package
  (`conan create . --build=missing -s compiler.cppstd=20`) exposing
  `find_package(torqus)` / `torqus::torqus`, with the option `enable_simd`.
  The consuming profile needs `compiler.cppstd=20` or later too.
- **vcpkg**: [`vcpkg.json`](vcpkg.json) is the manifest; the port file lives
  in a separate registry.

## References

- Ilaria Chillotti, Nicolas Gama, Mariya Georgieva, and Malika Izabachène.
  [*TFHE: Fast Fully Homomorphic Encryption over the Torus*](https://eprint.iacr.org/2018/421).
  Cryptology ePrint Archive, Paper 2018/421, 2018.
- Reference TFHE implementation. [*Security and Parameters*](https://tfhe.github.io/tfhe/security_and_params.html) --
  source of the n=630, N=1024 parameter set.
- [*lattice-estimator*](https://github.com/malb/lattice-estimator) --
  the security estimates above.

## Citing torqus

To cite torqus in academic papers, please use the following BibTeX entry.

```bibtex
@misc{torqus,
  author       = {Ryuhei Morita},
  title        = {torqus},
  howpublished = {\url{https://github.com/rysolis/torqus}},
  year         = {2026},
}
```

Please also state in the text the release version (such as 0.7.1) or the
commit ID of torqus you used, so that readers can reproduce your results.

## Acknowledgments

Special thanks to [EmotionX Inc.](https://www.emotionx.co.jp/) for its
ongoing support of torqus.
