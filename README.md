<div align="center">

<h1>torqus</h1>

[![CI](https://github.com/rysolis/torqus/actions/workflows/ci.yml/badge.svg)](https://github.com/rysolis/torqus/actions/workflows/ci.yml)
[![Lint](https://github.com/rysolis/torqus/actions/workflows/lint.yml/badge.svg)](https://github.com/rysolis/torqus/actions/workflows/lint.yml)
[![codecov](https://codecov.io/gh/rysolis/torqus/branch/main/graph/badge.svg)](https://codecov.io/gh/rysolis/torqus)
[![License: Apache 2.0](https://img.shields.io/badge/license-Apache--2.0-blue)](LICENSE)
[![Release](https://img.shields.io/github/v/release/rysolis/torqus)](https://github.com/rysolis/torqus/releases)
[![C++20](https://img.shields.io/badge/C%2B%2B-20-blue.svg)](CMakeLists.txt)

**torqus** (pronounced "torks" -- torque + Torus) is a C++20,
header-only TFHE library for mathematicians and developers, exposing
TLWE/TRLWE/TRGSW ciphertexts, leveled arithmetic, and gate bootstrapping
(AND, AND-NOT, ...) with opt-in runtime noise tracking.

</div>

**Concept:** a cryptography library a mathematician can actually read
and a developer can actually ship -- types and primitives named close
to the TFHE paper's own notation (`TLWE`/`TRLWE`/`TRGSW`, `n`/`N`,
`alpha`, ...) rather than hidden behind opaque byte buffers, so each
piece of code traces directly back to the paper construct it
implements -- engineered to the correctness and rigor a production
deployment needs, not just a research prototype.

Every noise/dimension parameter (`n`, `N`, `Bg`, `l`, `alpha`, ...) is a
compile-time template argument you choose yourself -- torqus ships no
fixed parameter set; pick whatever meets your own security, performance,
and post-bootstrap noise margin target (see [Bootstrap Noise
Bounds](#bootstrap-noise-bounds) -- `Bg`/`l` trade directly against how
much noise a `GateBootstrap` leaves behind, and `KeySwitch`'s own
decomposition params (`K`/`t`, `kst_params`) trade the same way against
the noise a `KeySwitch` adds).

## Table of Contents

- [Security Status](#security-status)
- [Supported Operations](#supported-operations)
- [Bootstrap Noise Bounds](#bootstrap-noise-bounds)
- [Usage](#usage)
  - [Quick Start](#quick-start)
  - [Conan](#conan)
  - [vcpkg](#vcpkg)
  - [CMake `add_subdirectory()` / `FetchContent`](#cmake-add_subdirectory--fetchcontent)
  - [Allocator](#allocator)
  - [Example: a homomorphic AND gate](#example-a-homomorphic-and-gate)
- [Developing torqus](DEVELOPING.md)
- [References](#references)

***

## Security Status

This is a from-scratch TFHE implementation and has **not** undergone an
independent third-party security audit. The noise tracker
(`tfhe/utility/analysis/`) enforces the noise bounds it's told to expect,
which catches parameter-mismatch bugs, but that is not a substitute for
a cryptographic review of the scheme's implementation itself. Treat it
accordingly before relying on it for anything security-critical.

`Runtime`/`PublicRuntime` take the random engine to use as an explicit
`Engine` template parameter -- this repository's own tests all pass
`RandomGenerator<std::mt19937>` (`tfhe/utility/random_generator.hpp`)
purely for its fixed, reproducible seed. `std::mt19937` is **not**
cryptographically secure (its full internal state is recoverable from
~624 successive 32-bit outputs), so never use it for real key/noise
generation. Pass a `SecureRandomEngine` (same header) instead -- see
[Quick Start](#quick-start). It is the ChaCha20 keystream (RFC 8439)
keyed with 256 bits from the OS CSPRNG via `std::random_device`, the
same seed-then-expand approach SEAL, OpenFHE and TFHE-rs take, and
costs only a few percent of key-generation time over `std::mt19937`.

Secret key bits (`tfhe/utility/secret_holder.hpp`) are zeroed on release
and, best-effort, locked out of swap (`mlock`/`VirtualLock`) for as long
as they're live -- the lock is best-effort only (e.g. it can fail under
`RLIMIT_MEMLOCK` on Linux), but the zeroing-on-release guarantee holds
regardless.

***

## Supported Operations

Everything below is reachable through the umbrella headers at `tfhe/`'s
root (see [Project Structure](DEVELOPING.md#project-structure)); each row links to
the umbrella header that pulls in its subdirectory.

| Category | Types / Operations | Header |
| --- | --- | --- |
| Ciphertexts | `TLWE`, `TRLWE`, `TRGSW` | [`tfhe/ciphertext.hpp`](include/tfhe/ciphertext.hpp) |
| Leveled arithmetic | `Add`, `Sub`, `KeySwitch`, `SampleExtract` | [`tfhe/operation.hpp`](include/tfhe/operation.hpp) |
| Bootstrap primitives | `BlindRotate`, `ExternalProduct`, `CMux`, `GateBootstrap` | [`tfhe/operation.hpp`](include/tfhe/operation.hpp) |
| Gates | `HomAnd`, `HomAndNot`, `HomOr`, `HomXor` | [`tfhe/gate.hpp`](include/tfhe/gate.hpp) |
| Plaintext codec | `Dial` (names a Torus value by one of `Resolution` evenly-spaced slots) | [`tfhe/cipher.hpp`](include/tfhe/cipher.hpp) |
| Ciphertext state | `Cipher` (hides whether a ciphertext is Lwe- or Rlwe-shaped) | [`tfhe/cipher.hpp`](include/tfhe/cipher.hpp) |
| Plaintext/ciphertext boundary | `Boundary` (`lift()`: plaintext -> `Cipher`, always available; `drop()`: `Cipher` -> plaintext, only once constructed with the secret -- see `has_secret()`), `PublicBoundary` (`lift()`-only, no secret at all) | [`tfhe/cipher.hpp`](include/tfhe/cipher.hpp) |
| Circuits | `BinaryExpansion` (gate-level binary expansion, built on `Cipher`), `Reslot` (bootstraps a `Cipher` onto a different `Dial` resolution) -- both own a `materialize()` method that `KeySwitch`es a `Cipher` back to Lwe-shaped | [`tfhe/circuit.hpp`](include/tfhe/circuit.hpp) |
| Serialization | wire (de)serialization for the ciphertext/key types above | [`tfhe/serialize.hpp`](include/tfhe/serialize.hpp) |

`Runtime::generate_public_key<Plaintext, PkSamples>()` (`tfhe/structure/key/public_key.hpp`)
works for any `Plaintext` `Runtime::encrypt()` itself supports, not just an
Lwe-shaped `Torus` -- a party holding the resulting `PublicKey` can encrypt
under that secret without ever seeing it, via `public_key::encrypt()` for a
Torus/`Poly<Torus,N>` message (Tlwe/Trlwe-shaped), or
`trgsw::public_encrypt()` (`tfhe/cryptor/detail/trgsw_cryptor.hpp`) for a
`Poly<UInt,N>` one -- e.g. a `CMux` selector bit nobody holding the secret
ever needs to see either.

Gates take Lwe-shaped ciphertexts in and return a fresh Rlwe-domain
ciphertext out (see the `HomAnd` example below); chaining several
together, as `BinaryExpansion` does, needs a `KeySwitch` back down to
Lwe between calls -- `Cipher` wraps a gate's raw `TLWE` in/out so a caller
never has to notice which shape it currently is, and `materialize()` does
the `KeySwitch` as a method call instead of every call site juggling raw
keys by hand.

***

## Bootstrap Noise Bounds

A bootstrapped gate decrypts correctly when the phase its `GateBootstrap`
rotates by stays within the gate's margin of the right value. That phase
is the gate's linear combination of its two inputs plus the rounding of
the modulus switch to Z/2N. Bootstrapping discards input noise, so from
the second layer of a circuit on, every input is a previous gate's output
(after `GateBootstrap` and `KeySwitch`) and carries the same variance at
any depth; that case decides the failure rate of the whole circuit.

`steady_state_gate_log2_failure_probability<Gate, Kst>()`
([`variance_noise.hpp`](include/tfhe/utility/analysis/variance_noise.hpp))
computes it from the parameter sets alone. For the 128-bit parameters
(n=630, N=1024, Bg=16, l=7, Lwe alpha=2⁻¹⁵, Rlwe alpha=2⁻²⁵, KeySwitch
K=2, t=11):

| Gate | Margin | Predicted σ at next bootstrap input | log2 failure probability |
| --- | --- | --- | --- |
| AND / OR / AND-NOT | 1/8 | 1.348×10⁻² | −65.6 |
| XOR | 1/4 | 2.478×10⁻² | −77.1 |

The predicted variances follow the average-case bounds of Chillotti et
al. (eprint 2018/421), which bound each decomposition digit's variance by
its squared magnitude bound, so they over-estimate: measured σ was about
1/2.4 of the prediction. Compare the failure probability against the
rate your use case can tolerate and choose `n`/`N`/`Bg`/`l`/`alpha`/`K`/`t`
accordingly.

To see the measured noise against the prediction, build with
`-DTORQUS_BUILD_TOOLS=ON` and run

```sh
<build-dir>/tools/noise-histogram <samples> out.csv [seed]
python3 tools/noise_histogram/plot_noise_histogram.py out.csv [out.png]
```

which runs a circuit of AND, OR, AND-NOT and XOR gates and plots a
histogram of the gate outputs' error, with the predicted Gaussian
overlaid. Each sample is one gate output and costs one bootstrap; the parameter set is fixed at the top of
[`noise_histogram.cpp`](tools/noise_histogram/noise_histogram.cpp).

For the per-step variance formulas, the breakdown behind these numbers,
measured results, and known limitations, see the
[Bootstrap Noise Bounds wiki page](https://github.com/rysolis/torqus/wiki/Bootstrap-Noise-Bounds)
([日本語](https://github.com/rysolis/torqus/wiki/Bootstrap-Noise-Bounds-ja)).

***

## Usage

### Quick Start

torqus is header-only, so trying it needs no package manager and no
build step for the library itself -- just get `include/` onto your
compiler's include path and start including headers:

```bash
git clone https://github.com/rysolis/torqus.git
c++ -std=c++20 -Itorqus/include your_program.cpp -o your_program
```

Using CMake instead: see [CMake `add_subdirectory()` /
`FetchContent`](#cmake-add_subdirectory--fetchcontent) below for the
`target_link_libraries(your_target PRIVATE torqus::torqus)` route.

Every `Runtime`/`PublicRuntime` needs a random engine satisfying
`std::uniform_random_bit_generator`, supplied as its own `Engine`
template parameter -- for real key/noise generation (as opposed to a
test wanting a fixed, reproducible seed), use `SecureRandomEngine`
(`tfhe/utility/random_generator.hpp`), never `std::mt19937`:

```cpp
#include "tfhe/utility/random_generator.hpp"

SecureRandomEngine rng;
Runtime<Lwe, SecureRandomEngine> runtime(rng);
```

See [Security Status](#security-status) for why.

Core usage (TLWE/TRLWE/TRGSW, leveled ops, gate bootstrapping) needs
nothing beyond a C++20 compiler; Boost (`libboost-dev`) is only pulled in
if you use the noise-tracking `Tracking` feature
(`tfhe/utility/analysis/`). See [Example: a homomorphic AND
gate](#example-a-homomorphic-and-gate) below for a full working program,
and [Supported Operations](#supported-operations) for what's available
to build with.

torqus imposes no optimization or debug flags of its own -- the CMake
target it installs (`torqus::torqus`) is a plain `INTERFACE` library that
only requires `cxx_std_20` and, optionally, the two feature macros above;
it carries no `-O*`/`-g` of any kind. Set `-O2`/`-O3`, `-march=native`,
`CMAKE_BUILD_TYPE`, etc. the same way you would for any other dependency
in your own project (e.g. `target_compile_options(your_target PRIVATE
-O3)`, or just your build type) -- torqus never overrides them.

By default, `encrypt()` samples real Gaussian noise for any param set
that opts into it via `noise_params<AlphaBits>` (`tfhe/params.hpp`). To
force every ciphertext back to exact/noiseless regardless of
`noise_params` -- e.g. for debugging against the old noiseless behavior --
define `TFHE_DISABLE_NOISE` before including any torqus header (in this
repository's own CMake build, the equivalent is `-DTFHE_ENABLE_NOISE=OFF`,
see [Developing torqus](DEVELOPING.md)).

`UInt` and `ModTorus<QBit>` (`primitive/uint.hpp`, `primitive/torus.hpp`)
store their raw value in a `uint32_t` by default. To make that a
`uint64_t` instead -- e.g. to run `ModTorus<64>`, or any `QBit` above
32 -- define `TORQUS_TORUS_BITS=64` before including any torqus header:

```bash
c++ -std=c++20 -DTORQUS_TORUS_BITS=64 -Itorqus/include your_program.cpp -o your_program
```

or, in this repository's own CMake build (or a consumer's, via
`torqus::torqus`), `-DTORQUS_TORUS_BITS=64` at configure time does the
same. This only changes the *default* word width: an individual
`ModTorus<QBit, Word>` (or `ModInt<P, Word>`) can always name a specific
`Word` (e.g. `ModTorus<48, uint64_t>`) regardless of this setting, and
existing code naming just `ModTorus<QBit>` picks up whatever the setting
resolves to. NEON acceleration (see [Performance &
Concurrency](DEVELOPING.md#performance--concurrency)) only covers 32-bit elements
today, so a 64-bit `Word` always takes the portable scalar add/sub path.

Beyond the plain-clone Quick Start above, vendoring `include/` as a git
submodule works the same way. For dependency-managed integration
instead, the C++ core is also packaged for two package managers under
the name `torqus`:

### Conan

[`conanfile.py`](conanfile.py) packages `include/` behind `find_package(torqus)`
(`torqus::torqus`), backed by this repository's own `install()` rules
(`CMakeLists.txt`) plus [`cmake/torqusConfig.cmake.in`](cmake/torqusConfig.cmake.in).
SIMD and noise sampling are exposed as the Conan options `enable_simd` and
`enable_noise`, mirroring the CMake options `TORQUS_ENABLE_SIMD` and
`TFHE_ENABLE_NOISE`:

```bash
conan create . --build=missing
```

This builds and exports the package to your local Conan cache; publishing to
ConanCenter is not set up yet, but is planned.

### vcpkg

[`vcpkg.json`](vcpkg.json) is the package manifest (name `torqus`).
Building it as a vcpkg **port** needs a `portfile.cmake` as well, which lives in a vcpkg registry rather than in
this repository -- see the project's vcpkg registry setup for that piece.
Publishing that registry (and thus `vcpkg install torqus` support) isn't
done yet, but is planned.

### CMake `add_subdirectory()` / `FetchContent`

No package manager and no install step needed: `torqus-libs`
(`torqus::torqus`) is a plain target defined in this repository's own
`CMakeLists.txt`, so pulling the repository into your own CMake project
gets you that target directly --

```cmake
include(FetchContent)
FetchContent_Declare(torqus
  GIT_REPOSITORY https://github.com/rysolis/torqus.git
  # "main" is a branch, not pinned -- for reproducible builds, use a
  # release tag or commit hash here instead.
  GIT_TAG main)
FetchContent_MakeAvailable(torqus)

target_link_libraries(your_target PRIVATE torqus::torqus)
```

Or, vendoring `torqus` as a git submodule instead of fetching it:

```cmake
add_subdirectory(path/to/torqus)

target_link_libraries(your_target PRIVATE torqus::torqus)
```

`PROJECT_IS_TOP_LEVEL` in this repository's own `CMakeLists.txt` keeps
its own test suite (GoogleTest, Boost, mimalloc, ...) from being pulled
into your build even if your project also has `BUILD_TESTING` on.

### Allocator

torqus does not replace your program's memory allocator; which allocator
to use is your application's decision. torqus allocates a buffer for every
polynomial and vector, though, so a fast allocator such as
[mimalloc](https://github.com/microsoft/mimalloc) speeds it up noticeably.
To use one, link it into your final executable:

```cmake
find_package(mimalloc CONFIG REQUIRED)
target_link_libraries(your_app PRIVATE torqus::torqus mimalloc)
```

Don't link it into a shared library or plugin instead: if the host
process uses a different allocator, memory allocated by one and freed by
the other crashes the process.

### Example: a homomorphic AND gate

Encrypt three bits under a single secret-holding party and chain two
`HomAnd` calls: [`Cipher`](include/tfhe/cipher.hpp) hides whether a
ciphertext is Lwe- or Rlwe-shaped, so a gate's raw `TLWE` in/out can be
wrapped/unwrapped at the call site without the caller having to track
which shape it currently is. `Party` below is this example's own class,
not something `tfhe/cipher.hpp` provides -- it owns both `Runtime`s and
the `BootstrapKey`/`KeySwitchKey` they produce, and crosses the
plaintext/ciphertext boundary through a `Boundary` built from those same
two `Runtime`s on the spot (see [Supported Operations](#supported-operations)
for `Boundary`/`PublicBoundary`, which a party holding only one secret, or
none, uses directly instead). A gate's result is Rlwe-shaped until
`materialize()`s it back down to Lwe-shaped via `KeySwitch`
(`Cipher::materialize<Kst>()`), so it can feed into another gate call.
`Cipher`, `Dial`, and `Boundary` come in through the single umbrella
header `tfhe/cipher.hpp` (see
[Project Structure](DEVELOPING.md#project-structure)) rather than
reaching into the subdirectory it pulls in for you:

```cpp
#include "primitive.hpp"

#include "tfhe/cipher.hpp"
#include "tfhe/gate/hom_and.hpp"
#include "tfhe/params.hpp"
#include "tfhe/utility/random_generator.hpp"

// 128-bit-security dimensions (see gate_bootstrap_test.cpp).
using Torus = ModTorus<32>;
using Lwe = lwe_params<tlwe_core_params<Torus, 630>, noise_params<15>>;
using Rlwe = rlwe_params<trlwe_core_params<Torus, 1024>, noise_params<25>>;
using Decomp = dcp_params<16, 7>;
using Kst = kst_params<2, 11>;

template <typename Engine>
class Party {
 public:
  explicit Party(Engine& eng)
      : lwe_runtime_(eng),
        rlwe_runtime_(eng),
        bk_(rlwe_runtime_.template generate_bootstrap_key<Lwe, Rlwe, Decomp>(
            lwe_runtime_.secret())),
        ksk_(lwe_runtime_
                 .template generate_key_switch_key<ExtractedLwe<Rlwe>, Lwe,
                                                    Kst>(
                     rlwe_runtime_.secret())) {}

  // 4 slots, true/false at indices 1/0, matching HomAnd's {0, 1/4}
  // message space.
  Cipher<Lwe, Rlwe> lift(bool bit) {
    return Cipher<Lwe, Rlwe>(
        Boundary<Lwe, Rlwe, Decomp, Engine>(lwe_runtime_, rlwe_runtime_)
            .template lift<4>(bit));
  }

  uint32_t drop(const Cipher<Lwe, Rlwe>& bit) {
    return Boundary<Lwe, Rlwe, Decomp, Engine>(lwe_runtime_, rlwe_runtime_)
        .template drop<4>(bit);
  }

  // Converts bit in place to Lwe-shaped via KeySwitch -- a no-op if
  // already ready.
  void materialize(Cipher<Lwe, Rlwe>& bit) {
    bit.template materialize<Kst>(ksk_);
  }

  const BootstrapKey<Rlwe::torus_type, Rlwe::N, Decomp::l, Lwe::n>&
  bootstrap_key() const {
    return bk_;
  }

 private:
  Runtime<Lwe, Engine> lwe_runtime_;
  Runtime<ParamsPack<Rlwe, Decomp>, Engine> rlwe_runtime_;
  BootstrapKey<Rlwe::torus_type, Rlwe::N, Decomp::l, Lwe::n> bk_;
  KeySwitchKey<Lwe::torus_type, Lwe::n, Kst::t, Rlwe::N> ksk_;
};

int main() {
  SecureRandomEngine eng;

  Party party(eng);

  Cipher<Lwe, Rlwe> a_ct = party.lift(true);
  Cipher<Lwe, Rlwe> b_ct = party.lift(false);
  Cipher<Lwe, Rlwe> c_ct = party.lift(true);

  Cipher<Lwe, Rlwe> ab_ct = tfhe::gate::HomAnd<Lwe, Rlwe, Decomp>::exec_impl(
      a_ct.ready(), b_ct.ready(), party.bootstrap_key());
  party.materialize(ab_ct);

  Cipher<Lwe, Rlwe> abc_ct = tfhe::gate::HomAnd<Lwe, Rlwe, Decomp>::exec_impl(
      ab_ct.ready(), c_ct.ready(), party.bootstrap_key());

  bool plaintext = party.drop(abc_ct);  // (true AND false) AND true = false
}
```

***

## References

- Ilaria Chillotti, Nicolas Gama, Mariya Georgieva, and Malika Izabachène.
  [*TFHE: Fast Fully Homomorphic Encryption over the Torus*](https://eprint.iacr.org/2018/421).
  Cryptology ePrint Archive, Paper 2018/421, 2018.
- Reference TFHE implementation. [*Security and Parameters*](https://tfhe.github.io/tfhe/security_and_params.html) --
  source of the 128-bit-security parameter set (n=630, N=1024) this repository's tests target.
