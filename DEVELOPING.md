# Developing torqus

This document is for building and testing this repository itself --
it's not needed just to *use* torqus as a library; see the
[README](README.md#getting-started) for that.

- [Building and Testing](#building-and-testing)
  - [On your machine](#on-your-machine)
  - [In Docker (same environment as CI)](#in-docker-same-environment-as-ci)
  - [Build options](#build-options)
- [Proofs](#proofs)
- [Releasing](#releasing)
- [Performance & Concurrency](#performance--concurrency)
- [Fixed-Size Collections: `std::array` vs `std::vector`](#fixed-size-collections-stdarray-vs-stdvector)
- [Project Structure](#project-structure)

***

## Building and Testing

There are two ways to build and run the test suite: directly on your
machine, which is quickest for day-to-day work, or in Docker, which is
the same environment CI uses. Both use the CMake presets in
[`CMakePresets.json`](CMakePresets.json). `torqus-libs` itself is a
header-only INTERFACE target with nothing to compile, so the one thing a
build produces is the test binary `test-torqus`.

### Requirements

- CMake 3.22+ and GCC 13+, Clang 18+ or Apple Clang 21+
- GoogleTest
- Boost (header-only: Rational, Multiprecision and Math, used by the noise
  analysis in `torqus/utility/analysis/`)
- mimalloc (optional; see [Build options](#build-options))

On macOS:

```bash
brew install cmake googletest boost mimalloc
```

On Ubuntu:

```bash
sudo apt-get install build-essential clang cmake libgtest-dev libboost-dev libmimalloc-dev
```

For Docker, you only need Docker itself.

### On your machine

```bash
cmake --preset clang-release
cmake --build --preset clang-release -j
ctest --test-dir build/clang/release
```

Use `gcc-release` for GCC, or `clang-debug` / `gcc-debug` for a debug
build; each preset builds into `build/<compiler>/<preset>/`. The full
suite runs gate bootstraps at production parameters and takes tens of
minutes. To run part of it, call the binary directly with a GoogleTest
filter:

```bash
build/clang/release/test/test-torqus --gtest_filter='NoiseFormula*:*KeySwitch*'
```

#### Tuned to your CPU

`clang-native-release`, `clang-native-debug`, `gcc-native-release` and
`gcc-native-debug` add `-march=native`, so the code is compiled for your
machine's exact CPU instead of a generic baseline. That is faster, but
the binary only runs on CPUs with the same features, so don't ship it or
use it in CI. To keep it from being mistaken for the portable
`test-torqus`, these presets set `TORQUS_NATIVE_BUILD`
([`test/CMakeLists.txt`](test/CMakeLists.txt)), which names the binary
`test-torqus-native-${CMAKE_SYSTEM_PROCESSOR}` (e.g.
`test-torqus-native-arm64`):

```bash
cmake --preset clang-native-release
cmake --build --preset clang-native-release -j
build/clang-native/release/test/test-torqus-native-arm64
```

### In Docker (same environment as CI)

Build the image once, from the repository root:

```bash
docker build -f Dockerfile -t torqus-libs .
```

Each command below mounts the source tree, runs inside the container and
exits; the build output lands in `build/` on your machine, so the test
binary can be re-run without rebuilding.

```bash
# Build (use gcc-debug, clang-release, ... the same way)
docker run --rm -v "$(pwd):/work" -w /work torqus-libs \
  bash -lc "cmake --preset gcc-debug && cmake --build --preset gcc-debug -j\$(nproc)"

# Test
docker run --rm -v "$(pwd):/work" -w /work torqus-libs \
  ctest --test-dir build/gcc/debug
```

### Build options

These apply to both ways above; pass them at configure time, e.g.
`cmake --preset clang-release -DTORQUS_USE_MIMALLOC=OFF`.

- **`TORQUS_USE_MIMALLOC`** (default `ON`): when mimalloc is found, link it
  into this repository's own test and tool executables, which run
  noticeably faster with it. It never reaches programs that use
  `torqus::torqus` (see [Performance](README.md#using-torqus-in-your-application)). Set `OFF` to run
  the tests on the system allocator.
- **`TORQUS_TEST_FAST_DEBUG`** (default `ON`): builds `test-torqus` with
  `-O3` even under the debug presets, because the bootstrap and
  key-switch tests are unusably slow at `-O0`. `-O3` is what Release uses,
  and GCC vectorizes the schoolbook product's loops at `-O3` but not at
  `-O2`. Debug's flags still leave
  `NDEBUG` undefined, so assertions such as `assert(other.size() ==
  this->size())` (`torqus/algebra/vector.hpp`) stay active. Set `OFF` to step
  through a test in a debugger at `-O0`.
- **`TORQUS_BUILD_FUZZERS`** (default `OFF`): builds the fuzzers below.

### Fuzzing

`test/fuzz/` holds libFuzzer harnesses for the deserializers, the only code
that reads untrusted input: `from_bytes` of each ciphertext and key type,
`read_enveloped`, and `read_secret` from a span and from a stream. Each one
must reject anything but a valid encoding with `serialize::format_error`,
without crashing, reading out of bounds or running out of memory. They need
Clang's libFuzzer, which the Docker image has and Apple Clang lacks:

```bash
docker run --rm -v "$(pwd):/work" -w /work torqus-libs \
  bash -lc "cmake --preset clang-fuzz && cmake --build --preset clang-fuzz -j\$(nproc) &&
            ctest --test-dir build/clang/fuzz -j11 --output-on-failure"
```

ctest first runs `fuzz-corpus`, which writes a valid encoding of each type as
the starting corpus, then runs every fuzzer at once for
`TORQUS_FUZZ_SECONDS` (default 60; set it at configure time). A failing
input is kept under `build/clang/fuzz/test/fuzz/artifacts/<target>/`; re-run
it with `build/clang/fuzz/test/fuzz/fuzz-<target> <input>`. CI runs them for
60 seconds a target on pull requests that touch serialization, and for 10
minutes a target every week (`.github/workflows/fuzz.yml`).

## Proofs

[`proofs/lean/`](proofs/lean) holds Lean 4 proofs, on top of Mathlib, about
the algorithms the headers implement. They are built on their own and do not
affect the C++ build; CI builds them in
[`lean.yml`](.github/workflows/lean.yml) when `proofs/lean/` changes. What is
proved, what the proofs assume, and how to build, review and write them is in
[`proofs/lean/README.md`](proofs/lean/README.md).

## Releasing

The version is `project(VERSION)` in [`CMakeLists.txt`](CMakeLists.txt):
[`conanfile.py`](conanfile.py) reads it from there, and
[`vcpkg.json`](vcpkg.json) repeats it. The
[`version.yml`](.github/workflows/version.yml) workflow checks that
`vcpkg.json` agrees, and on a tag push, that the tag names that version.

1. In a pull request, set the version in `CMakeLists.txt` and `vcpkg.json` to
   the release's `X.Y.Z`, and merge it.
2. Tag that commit on `main` as `vX.Y.Z` and publish a GitHub release for the
   tag.

A release candidate keeps the files at `X.Y.Z` (`project(VERSION)` takes no
pre-release suffix) and is tagged `vX.Y.Z-rc.N`; publish its GitHub release as
a pre-release. The release itself then tags the same version `vX.Y.Z`.

## Performance & Concurrency

torqus has no hand-written SIMD: its loops are plain loops, left to the
compiler to vectorize. Clang vectorizes the Poly/Vector add-sub loops
(`torqus/algebra/detail/bulk_arithmetic.hpp`) and the schoolbook product at
`-O2` and `-O3`, GCC only at `-O3`. With `NDEBUG` undefined, the `assert` in
`ModInt::from_reduced` keeps the `ModInt` add-sub loops scalar. The `rotate`
expressions are not vectorized.

On x86-64 the compiler uses 128-bit SSE unless told it may use more: pass
`-mavx2`, `-march=x86-64-v3` or `-march=native` (the `*-native-*` presets) for
AVX2. On AArch64 it always uses NEON.

Separately, a fixed-size `detail::ThreadPool` (`torqus/utility/thread_pool.hpp`)
is not wired into any operation in this repository and is not part of the
stable API (see the README's API stability section). Further
computational acceleration (GPU, ...) is intentionally left to
downstream forks -- this repository optimizes for
the correctness and readability of the reference implementation, not for
raw throughput.

## Fixed-Size Collections: `std::array` vs `std::vector`

Several types hold a count of elements that's fixed at compile time via a
template parameter, but the element type isn't a numeric primitive
`Vector<T,Size>` (`torqus/algebra/vector.hpp`) can store inline (e.g. `TRLWE`,
`TRGSW`) -- so `Vector<T,Size>` itself isn't an option, and the
choice is between `std::array<T,Size>` and `std::vector<T>`.

Since the element types here already hold their own data out-of-line (a
`TRLWE`'s `Poly`/`Vector` members), the element itself is cheap to move regardless of which outer
container holds it -- so the deciding factor is the outer container's own
footprint, not move cost:

- **`std::array<T,Size>`** when `Size` is small and bounded by design
  (a decomposition length `l` ~6-7, a one-hot output width `H` ~4).
  Inlining is cheap, needs no extra allocation, and the count is visible
  in the type. Used by `TRGSW` (`2*l` `TRLWE` rows) and
  `BinaryExpansion::exec()`'s return type.
- **`std::vector<T>`** when `Size`, though fixed at compile time, can be
  large in realistic use (an LWE dimension `n` ~630). Inlining that many
  elements would make the outer type itself expensive to construct, copy,
  or pass around. Used by `BootstrapKey` (`n` `TRGSW`s).

When adding a new fixed-size, non-primitive collection, pick based on
which side of that line its `Size` realistically falls on, and say why in
a comment next to the storage member (see the ones above).

## Project Structure

```text
torqus/
├── CMakeLists.txt
├── CMakePresets.json
├── conanfile.py          # Conan recipe (package name "torqus")
├── vcpkg.json            # vcpkg manifest (package name "torqus")
├── cmake/
│   └── torqusConfig.cmake.in   # find_package(torqus) support
├── Dockerfile
├── include/
│   └── torqus/                 # everything is in namespace torqus
│       ├── algebra.hpp         # umbrella: Poly / Vector ring arithmetic
│       ├── primitive.hpp       # umbrella: modint, torus, uint
│       ├── algebra/            # polynomials, vectors, ring arithmetic (detail/: add-sub loops, coefficient expressions, schoolbook polynomial multiplication)
│       ├── primitive/          # modint, torus, uint, and their concepts
│       ├── params.hpp          # parameter types (tlwe_core_params, dcp_params, noise_params, ...)
│       ├── secret_key.hpp      # SecretKey<Params>: one secret key, data only
│       ├── encryptor.hpp       # Encryptor<Key, Engine>: encrypts under a SecretKey or a PublicKey
│       ├── decryptor.hpp       # Decryptor<Params>: decrypts under a SecretKey
│       ├── key_generation.hpp  # generate_keys, generate_bootstrap_key, generate_key_switch_key, generate_public_key
│       ├── ciphertext.hpp      # -> structure/ciphertext/: TLWE / TRLWE / TRGSW
│       ├── key.hpp             # -> structure/key/: bootstrap / key-switch / public / eval keys
│       ├── operation.hpp       # -> operation/: leveled ops, bootstrap primitives
│       ├── gate.hpp            # -> gate/: homomorphic gates (AND, AND-NOT, OR, XOR)
│       ├── cipher.hpp          # -> cipher/: Dial, and the Cipher<Lwe> alias
│       ├── evaluator.hpp       # Evaluator: holds an EvalKey, runs the gates and circuits with it
│       ├── circuit.hpp         # -> circuit/: gate-level circuits (BinaryExpansion, Reslot)
│       ├── math.hpp            # -> math/: modulus switching
│       ├── serialize.hpp       # -> serialize/: wire (de)serialization
│       ├── transport.hpp       # direct vs. serialized hand-off between protocol roles
│       ├── cryptor.hpp         # Cryptor<Params, Engine>, used internally by Encryptor and key generation
│       ├── concept/            # tlwe_concept/trlwe_concept/... constraints on Params types
│       └── utility/            # noise analysis, secret buffer, random generator, ...
├── proofs/
│   └── lean/             # Lean 4 proofs of the algorithms (see proofs/lean/README.md)
├── test/
│   ├── compile/          # compile-only interface/contract tests
│   ├── consumer/         # an application's CMake project; CI builds the README example with it
│   ├── fuzz/             # libFuzzer harnesses for the deserializers (see Fuzzing)
│   ├── runtime/          # GoogleTest runtime tests
│   ├── support/          # shared test headers: parameter sets, zero_noise for exact ciphertexts, noise tracking
│   └── test.cpp
└── README.md
```
