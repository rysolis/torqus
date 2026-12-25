# Developing torqus

This document is for building and testing this repository itself --
it's not needed just to *use* torqus as a library; see the
[README](README.md#getting-started) for that.

- [Building and Testing](#building-and-testing)
  - [On your machine](#on-your-machine)
  - [In Docker (same environment as CI)](#in-docker-same-environment-as-ci)
  - [Build options](#build-options)
- [Proofs](#proofs)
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

- CMake 3.22+ and a C++20 compiler (GCC or Clang)
- GoogleTest
- Boost (header-only: Rational, Multiprecision and Math, used by the noise
  analysis in `tfhe/utility/analysis/`)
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
- **`TFHE_TEST_FAST_DEBUG`** (default `ON`): builds `test-torqus` with
  `-O3` even under the debug presets, because the bootstrap and
  key-switch tests are unusably slow at `-O0`. `-O3` is what Release uses,
  and GCC vectorizes the schoolbook product's loops at `-O3` but not at
  `-O2`. Debug's flags still leave
  `NDEBUG` undefined, so assertions such as `assert(other.size() ==
  this->size())` (`algebra/vector.hpp`) stay active. Set `OFF` to step
  through a test in a debugger at `-O0`.
- **`TFHE_ENABLE_NOISE`** (default `ON`): `encrypt()` samples real Gaussian
  noise for parameter sets that opt in via `noise_params<AlphaBits>`
  (`tfhe/params.hpp`). Set `OFF` to make every ciphertext exact.

## Proofs

[`proofs/lean/`](proofs/lean) holds Lean 4 proofs, on top of Mathlib, about
the algorithms the headers implement: each C++ routine is restated as a Lean
definition, and theorems state what it computes. `TorqusProofs/Examples.lean`
checks the definitions on small cases by evaluation. The proofs are built on
their own and do not affect the C++ build; CI builds them in
[`lean.yml`](.github/workflows/lean.yml) when `proofs/lean/` changes.

Each file is split by banners into what a reviewer reads and what only Lean
needs to check:

- **REVIEW: model of the C++ code** -- the Lean definitions of a C++
  routine. Each docstring quotes the C++ it mirrors; check them line by line
  against it and against the header the banner names.
- **REVIEW: specification** -- the mathematical objects the results are
  stated in. Each docstring says what to check.
- **NOT FOR REVIEW: proof steps** -- the definitions and lemmas the proofs
  use. Lean checks them; they need not be read.
- **REVIEW: results** -- the theorems. Read each statement up to `:= by`;
  the proof after it need not be read.

A result's statement mentions only definitions under a REVIEW banner, so a
review that checks those definitions and the statements covers everything.

A proof Lean accepts is correct, however hard it is to follow, as long as
it does not use `sorry`. What a review has to settle is whether the model
matches the C++ and whether the statements say what is wanted.

### What the proofs assume

The proofs hold for the Lean models. That they say something about the C++
rests on the following, which Lean does not check:

- **Each model matches the C++ it mirrors.** This is checked by review,
  against the C++ quoted in each model's docstring.
- **A `ModTorus<QBit, Word>` is `ZMod (2^QBit)`**, as every operation masks
  its result to `QBit` bits. The schoolbook product's left operand and the
  secret key coefficient `tlwe::decrypt` multiplies by, each a
  `BasicUInt<Word>`, are residues modulo `2^w` (`w` the width of `Word`, at
  least `QBit`), and `BasicUInt * ModTorus` masks the product to `QBit` bits.
  As `2^QBit` divides `2^w`, that is the product of the `BasicUInt`'s residue
  modulo `2^QBit`, so both operands are taken in `ZMod (2^QBit)`.
- **`Vector` and `Poly` add and subtract coefficient by coefficient.** The
  models follow the scalar loop of `simd_ops::add_assign` and `sub_assign`
  ([`simd_ops.hpp`](include/algebra/detail/simd_ops.hpp)); that the NEON
  lanes used in its place compute the same is not proved.
- **A gadget base is a power of two, at least 2, and its digits fit in the
  Torus** (`Bbit * l <= QBit`). The decomposition theorems take both as
  hypotheses. The C++ checks the first in `decompose_concept` and
  `kst_concept` ([`concept/tfhe.hpp`](include/tfhe/concept/tfhe.hpp)), and the
  second with a `static_assert` in `GadgetRepr` and in `KeySwitch`.
- **`mod_switch`'s modulus `M` is `2^m`, with `m < 64`, and its Torus widths
  are at most 64.** The theorems take both. The C++ requires `M` to be a power
  of two, and `ModInt<M>`, which holds the result in a `uint32_t` or
  `uint64_t`, does not compile for `M = 0`. Each `mod_switch` computes in
  `uint64_t` and checks with a `static_assert` that its widths fit.
- **A `GadgetRepr` or `KeySwitch` digit `d` is the `uint_for_t<Torus>`
  holding `d mod 2^w`** ([`uint.hpp`](include/primitive/uint.hpp)); the model
  returns `d`.
- **Index arithmetic does not overflow** in `size_t`: `i + j` in the
  schoolbook product, `i + 2N - m'` in `rotate` and `N + p - i` in
  `SampleExtract`, with `N` a ring dimension.
- **`SampleExtract`'s `p` is below `N`.** The model takes `p` in `Fin N`; the
  C++ throws `std::out_of_range` for any other `p`.
- **`rotate`'s `uint32_t m` and the model's natural number `m` agree**, as
  only `m % (2N)` is used.
- **Lean's kernel and Mathlib are sound**, at the versions pinned in
  [`lean-toolchain`](proofs/lean/lean-toolchain) and
  [`lake-manifest.json`](proofs/lean/lake-manifest.json).

### Building

Install elan, which installs the Lean version pinned in
[`lean-toolchain`](proofs/lean/lean-toolchain) on first use:

```bash
brew install elan-init     # macOS
curl -sSf https://raw.githubusercontent.com/leanprover/elan/master/elan-init.sh | sh   # Linux
```

Then fetch Mathlib's prebuilt files (about 8 GB, under `proofs/lean/.lake/`;
without them Mathlib itself is compiled, which takes hours) and build:

```bash
cd proofs/lean
lake exe cache get
lake build
```

A theorem not yet proved ends in `sorry` and shows up as a `declaration uses
'sorry'` warning. CI builds with `--wfail`, which fails on any warning, so a
`sorry` (or any other warning) does not pass CI. To check the same locally:

```bash
lake build --wfail
```

### Writing proofs

- **Model the C++ as it is written.** Keep its structure, so each Lean
  definition can be compared with the code it mirrors: one definition per
  loop body, the same index arithmetic, the same order of loops, and the
  same operations passed in as parameters (`add_op` and `sub_op`). A
  `ModTorus<QBit>` is `ZMod (2^QBit)`. Bit operations on a word stay bit
  operations (`>>>`, `<<<`, `&&&`) on a natural number, reduced modulo
  `2^w` wherever the C++ can wrap. Lean's `>>>` and `<<<` bind tighter than
  `%`, so write `(x % 2 ^ 64) >>> d`, not `x % 2 ^ 64 >>> d`.
- **Check each model on small cases** in `TorqusProofs/Examples.lean` with
  `decide`, before proving anything about it. Choose a modulus large enough
  that a wrong value is not equal to the right one by accident. Where the
  C++ can be called on the same input, take the expected values from it.
- **Put each declaration under its banner.** State each result in terms of
  REVIEW definitions only; anything else it needs goes under NOT FOR REVIEW,
  `private` unless another file's proofs use it.
- **Leave soundness to the kernel.** Do not declare an `axiom`, and do not use
  `native_decide`, which trusts compiled code instead of the kernel. `#print
  axioms` on a result should list only `propext`, `Classical.choice` and
  `Quot.sound`.
- Follow [Mathlib's style](https://leanprover-community.github.io/contribute/style.html):
  its file header, naming and 100-column lines.

## Performance & Concurrency

Poly/Vector add-sub -- and so every ciphertext type built on them
(TLWE/TRLWE/TRGSW's own `+`/`-`) -- use ARM NEON when available
(`algebra/detail/simd_ops.hpp`), falling back to scalar elsewhere; on by
default, this can be switched off by defining `TORQUS_DISABLE_SIMD`
before including any torqus header (in this repository's own CMake
build, `-DTORQUS_ENABLE_SIMD=OFF` does the same).

Separately, a fixed-size `ThreadPool` (`tfhe/utility/thread_pool.hpp`) is
available but not yet wired into any operation in this repository --
usable as-is by a downstream implementation wanting to batch independent
gate/ciphertext work across threads. Beyond SIMD add-sub, further
computational acceleration (GPU, ...) is intentionally left to
downstream forks -- this repository optimizes for
the correctness and readability of the reference implementation, not for
raw throughput.

## Fixed-Size Collections: `std::array` vs `std::vector`

Several types hold a count of elements that's fixed at compile time via a
template parameter, but the element type isn't a numeric primitive
`Vector<T,Size>` (`algebra/vector.hpp`) can store inline (e.g. `TRLWE`,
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
│   ├── algebra.hpp       # umbrella: Poly / Vector ring arithmetic
│   ├── primitive.hpp     # umbrella: modint, torus, uint
│   ├── algebra/          # polynomials, vectors, ring arithmetic (detail/: SIMD, schoolbook polynomial multiplication)
│   ├── primitive/        # modint, torus, uint, and their concepts
│   └── tfhe/
│       ├── params.hpp          # parameter types (tlwe_core_params, dcp_params, noise_params, ...)
│       ├── feature.hpp         # Tracking feature tag
│       ├── secret_key.hpp      # SecretKey<Params>: one secret key, data only
│       ├── encryptor.hpp       # Encryptor<Key, Engine, Feature...>: encrypts under a SecretKey or a PublicKey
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
│       └── utility/            # noise tracking, secret holder, random generator, ...
├── proofs/
│   └── lean/             # Lean 4 proofs of the algorithms (see Proofs)
├── test/
│   ├── compile/          # compile-only interface/contract tests
│   ├── runtime/          # GoogleTest runtime tests
│   └── test.cpp
└── README.md
```
