// Copyright 2026, Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

// Samples the real noise of a bootstrapped gate circuit and writes it as CSV
// for plot_noise_histogram.py, together with VarianceNoisePolicy's predicted
// standard deviations and log2 failure probability.
//
// Two stages are recorded:
//   output -- error of a gate output after GateBootstrap + KeySwitch, i.e.
//             the noise every ciphertext in a bootstrapped circuit carries.
//   input  -- error of the phase the next GateBootstrap rotates by: two such
//             outputs combined by the gate's linear part, then modulus
//             switched to Z/2N. Decryption fails when |error| >= margin.
//
// Every sample is independent: 2*<samples> gate outputs are bootstrapped
// (in parallel), each output contributes one output-stage sample, and
// outputs (2k, 2k+1) are combined into the k-th input-stage sample. Only
// the bootstrap and key-switch keys are shared, as in real use.
//
// Usage: noise_histogram <and|or|and_not|xor> <samples> <out.csv> [seed=0]

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <mutex>
#include <random>
#include <string>
#include <thread>
#include <vector>

#include "tfhe/gate.hpp"
#include "tfhe/operation.hpp"
#include "tfhe/params.hpp"
#include "tfhe/runtime.hpp"
#include "tfhe/utility/analysis/variance_noise.hpp"
#include "tfhe/utility/random_generator.hpp"

namespace {

// The README's 128-bit parameter set (test/support/params.hpp's
// ProductionParams). Edit here to inspect another set.
using Lwe = lwe_params<tlwe_core_params<ModTorus<32>, 630>, noise_params<15>>;
using Rlwe =
    rlwe_params<trlwe_core_params<ModTorus<32>, 1024>, noise_params<25>>;
using Decomp = dcp_params<16, 7>;
using Kst = kst_params<2, 11>;

using Torus = Lwe::torus_type;
using rTorus = Rlwe::torus_type;
constexpr uint32_t n = Lwe::n;
constexpr uint32_t N = Rlwe::N;
constexpr uint32_t M = 2 * N;

using Engine = RandomGenerator<std::mt19937>;

double signed_torus(double t) { return t >= 0.5 ? t - 1.0 : t; }

TLWE<Torus, n> add(const TLWE<Torus, n>& x, const TLWE<Torus, n>& y) {
  return tfhe::leveled::Add<Lwe>::exec_impl(x, y);
}

TLWE<Torus, n> sub(const TLWE<Torus, n>& x, const TLWE<Torus, n>& y) {
  return tfhe::leveled::Sub<Lwe>::exec_impl(x, y);
}

// The gate's linear part, applied to the two input ciphertexts (or, with
// plaintext arguments, to their ideal messages).
template <typename Gate>
struct LinearPart;

template <typename L, typename R, typename D,
          template <typename, typename, typename> class B>
struct LinearPart<tfhe::gate::HomAnd<L, R, D, B>> {
  static TLWE<Torus, n> apply(const TLWE<Torus, n>& x,
                              const TLWE<Torus, n>& y) {
    TLWE<Torus, n> offset;
    offset.b() = -Torus(1u, 8u);
    return add(offset, add(x, y));
  }
  static double ideal(double x, double y) { return x + y - 0.125; }
};

template <typename L, typename R, typename D,
          template <typename, typename, typename> class B>
struct LinearPart<tfhe::gate::HomOr<L, R, D, B>> {
  static TLWE<Torus, n> apply(const TLWE<Torus, n>& x,
                              const TLWE<Torus, n>& y) {
    TLWE<Torus, n> offset;
    offset.b() = Torus(1u, 8u);
    return add(offset, add(x, y));
  }
  static double ideal(double x, double y) { return x + y + 0.125; }
};

template <typename L, typename R, typename D,
          template <typename, typename, typename> class B>
struct LinearPart<tfhe::gate::HomAndNot<L, R, D, B>> {
  static TLWE<Torus, n> apply(const TLWE<Torus, n>& x,
                              const TLWE<Torus, n>& y) {
    TLWE<Torus, n> offset;
    offset.b() = Torus(1u, 8u);
    return add(offset, sub(x, y));
  }
  static double ideal(double x, double y) { return x - y + 0.125; }
};

template <typename L, typename R, typename D,
          template <typename, typename, typename> class B>
struct LinearPart<tfhe::gate::HomXor<L, R, D, B>> {
  static TLWE<Torus, n> apply(const TLWE<Torus, n>& x,
                              const TLWE<Torus, n>& y) {
    TLWE<Torus, n> sum = add(x, y);
    return add(sum, sum);
  }
  static double ideal(double x, double y) { return 2.0 * (x + y); }
};

// Phase of ct after GateBootstrap's modulus switch to Z/2N, as a torus value.
double modswitched_phase(const UInt::raw_value_type* secret,
                         const TLWE<Torus, n>& ct) {
  uint64_t phase = mod_switch<M>(static_cast<Torus>(ct.b())).value();
  for (uint32_t i = 0; i < n; ++i) {
    uint64_t a = mod_switch<M>(static_cast<Torus>(ct.a()[i])).value();
    phase += (M - (secret[i] * a) % M);
  }
  return static_cast<double>(phase % M) / M;
}

using Clock = std::chrono::steady_clock;

double seconds_since(Clock::time_point start) {
  return std::chrono::duration<double>(Clock::now() - start).count();
}

// Reports bootstrap progress to stderr about every 5%, with the elapsed
// time and a linear estimate of the time left. Safe to call from every
// worker thread.
class Progress {
 public:
  explicit Progress(uint32_t total)
      : total_(total), step_(std::max(1u, total / 20)) {}

  void done_one() {
    uint32_t done = ++done_;
    if (done % step_ != 0 && done != total_) {
      return;
    }
    double elapsed = seconds_since(start_);
    double left = elapsed / done * (total_ - done);
    std::lock_guard<std::mutex> lock(mutex_);
    std::cerr << "bootstraps " << done << '/' << total_ << ", "
              << static_cast<int>(elapsed) << " s elapsed, about "
              << static_cast<int>(left) << " s left" << std::endl;
  }

 private:
  uint32_t total_;
  uint32_t step_;
  std::atomic<uint32_t> done_{0};
  Clock::time_point start_ = Clock::now();
  std::mutex mutex_;
};

template <typename Gate>
int run(uint32_t samples, const std::string& path, uint32_t seed) {
  const uint32_t outputs = 2 * samples;
  Clock::time_point keygen_start = Clock::now();
  Engine eng(seed);
  Runtime<Lwe, Engine> lwe_runtime(eng);
  Runtime<ParamsPack<Rlwe, Decomp>, Engine> rlwe_runtime(eng);
  auto bk = rlwe_runtime.template generate_bootstrap_key<Lwe, Rlwe, Decomp>(
      lwe_runtime.secret());
  auto ksk =
      lwe_runtime
          .template generate_key_switch_key<ExtractedLwe<Rlwe>, Lwe, Kst>(
              rlwe_runtime.secret());
  std::cerr << "keys generated in "
            << static_cast<int>(seconds_since(keygen_start)) << " s"
            << std::endl;

  // Gate outputs carrying known bits. Their inputs are fresh, but
  // bootstrapping discards input noise, so each carries the noise of any
  // gate output in a circuit. Encryption shares one engine, so it runs
  // here; only the bootstraps run in parallel.
  std::mt19937 bits(seed + 1);
  std::vector<TLWE<Torus, n>> lhs(outputs);
  std::vector<TLWE<Torus, n>> rhs(outputs);
  std::vector<double> message(outputs);
  for (uint32_t i = 0; i < outputs; ++i) {
    bool a = (bits() & 1u) != 0;
    bool b = (bits() & 1u) != 0;
    lhs[i] = lwe_runtime.encrypt(a ? Torus(1u, 4u) : Torus(0u));
    rhs[i] = lwe_runtime.encrypt(b ? Torus(1u, 4u) : Torus(0u));
    message[i] = (a && b) ? 0.25 : 0.0;
  }

  std::vector<TLWE<Torus, n>> out_ct(outputs);
  uint32_t threads = std::max(1u, std::thread::hardware_concurrency());
  std::cerr << "running " << outputs << " bootstraps on " << threads
            << " threads" << std::endl;
  Progress progress(outputs);
  std::vector<std::thread> workers;
  for (uint32_t w = 0; w < threads; ++w) {
    workers.emplace_back([&, w] {
      for (uint32_t i = w; i < outputs; i += threads) {
        out_ct[i] =
            tfhe::gate::HomAnd<Lwe, Rlwe, Decomp>::template exec_impl<Kst>(
                lhs[i], rhs[i], bk, ksk);
        progress.done_one();
      }
    });
  }
  for (auto& worker : workers) {
    worker.join();
  }

  using Shape = GateNoiseShape<Gate>;
  double output_variance = gate_output_variance<Lwe, Rlwe, Decomp, Kst>();
  double input_variance =
      gate_bootstrap_input_variance<Gate>(output_variance, output_variance);
  double log2_pfail = steady_state_gate_log2_failure_probability<Gate, Kst>();

  std::ofstream out(path);
  out << "# margin=" << Shape::margin << '\n'
      << "# predicted_output_stddev=" << std::sqrt(output_variance) << '\n'
      << "# predicted_input_stddev=" << std::sqrt(input_variance) << '\n'
      << "# log2_failure_probability=" << log2_pfail << '\n'
      << "stage,error\n";

  for (uint32_t i = 0; i < outputs; ++i) {
    double phase = static_cast<double>(lwe_runtime.decrypt(out_ct[i]));
    out << "output," << signed_torus(phase - message[i]) << '\n';
  }

  uint32_t failures = 0;
  for (uint32_t k = 0; k < samples; ++k) {
    uint32_t i = 2 * k;
    uint32_t j = 2 * k + 1;
    TLWE<Torus, n> combined = LinearPart<Gate>::apply(out_ct[i], out_ct[j]);
    double ideal = LinearPart<Gate>::ideal(message[i], message[j]);
    double error = signed_torus(std::fmod(
        modswitched_phase(lwe_runtime.secret(), combined) - ideal + 2.0, 1.0));
    out << "input," << error << '\n';
    if (std::abs(error) >= Shape::margin) {
      ++failures;
    }
  }

  std::cerr << "predicted output stddev: " << std::sqrt(output_variance)
            << "\npredicted input stddev:  " << std::sqrt(input_variance)
            << "\nlog2 failure probability: " << log2_pfail
            << "\nobserved failures: " << failures << '/' << samples << '\n';
  return 0;
}

}  // namespace

int main(int argc, char** argv) {
  if (argc < 4) {
    std::cerr << "usage: " << argv[0]
              << " <and|or|and_not|xor> <samples> <out.csv> [seed]\n";
    return 2;
  }
  std::string gate = argv[1];
  auto samples = static_cast<uint32_t>(std::stoul(argv[2]));
  std::string path = argv[3];
  uint32_t seed = argc > 4 ? static_cast<uint32_t>(std::stoul(argv[4])) : 0;

  if (gate == "and") {
    return run<tfhe::gate::HomAnd<Lwe, Rlwe, Decomp>>(samples, path, seed);
  }
  if (gate == "or") {
    return run<tfhe::gate::HomOr<Lwe, Rlwe, Decomp>>(samples, path, seed);
  }
  if (gate == "and_not") {
    return run<tfhe::gate::HomAndNot<Lwe, Rlwe, Decomp>>(samples, path, seed);
  }
  if (gate == "xor") {
    return run<tfhe::gate::HomXor<Lwe, Rlwe, Decomp>>(samples, path, seed);
  }
  std::cerr << "unknown gate: " << gate << '\n';
  return 2;
}
