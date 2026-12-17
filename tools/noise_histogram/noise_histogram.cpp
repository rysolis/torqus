// Copyright 2026, Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

// Samples the real noise of gate outputs in a bootstrapped circuit and
// writes it as CSV for plot_noise_histogram.py, together with
// VarianceNoisePolicy's predicted standard deviation.
//
// The circuit has kLayers layers of <width> gates; the gates of a layer
// are all of one kind, cycling through AND, OR, AND-NOT and XOR. Layer 0
// takes fresh encryptions of random bits, and gate i of every later layer
// takes outputs i and i+1 (mod width) of the layer before it. Each gate is
// GateBootstrap followed by KeySwitch, and each output contributes one
// sample: its decrypted phase minus the bit the circuit computes in the
// clear. A gate that decrypts wrongly shows up as an error near +-1/4.
//
// Usage: noise_histogram <samples> <out.csv> [seed=0]
// <samples> is rounded up to a multiple of kLayers.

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
constexpr uint32_t n = Lwe::n;
constexpr uint32_t N = Rlwe::N;

using Engine = RandomGenerator<std::mt19937>;
using Ciphertext = TLWE<Torus, n>;
using BootstrapKey = tfhe::gate::HomAnd<Lwe, Rlwe, Decomp>::bootstrap_key_type;
using KeySwitchKeyType = KeySwitchKey<Torus, n, Kst::t, N>;

template <typename Gate>
Ciphertext apply(const Ciphertext& x, const Ciphertext& y,
                 const BootstrapKey& bk, const KeySwitchKeyType& ksk) {
  return tfhe::leveled::KeySwitch<ExtractedLwe<Rlwe>, Lwe, Kst>::exec_impl(
      Gate::exec_impl(x, y, bk), ksk);
}

struct GateKind {
  const char* name;
  Ciphertext (*apply)(const Ciphertext&, const Ciphertext&, const BootstrapKey&,
                      const KeySwitchKeyType&);
  bool (*truth)(bool, bool);
};

constexpr uint32_t kLayers = 4;
const GateKind kGates[kLayers] = {
    {"and", apply<tfhe::gate::HomAnd<Lwe, Rlwe, Decomp>>,
     [](bool a, bool b) { return a && b; }},
    {"or", apply<tfhe::gate::HomOr<Lwe, Rlwe, Decomp>>,
     [](bool a, bool b) { return a || b; }},
    {"and_not", apply<tfhe::gate::HomAndNot<Lwe, Rlwe, Decomp>>,
     [](bool a, bool b) { return a && !b; }},
    {"xor", apply<tfhe::gate::HomXor<Lwe, Rlwe, Decomp>>,
     [](bool a, bool b) { return a != b; }},
};

double encode(bool bit) { return bit ? 0.25 : 0.0; }

// t - message as a signed torus value in [-1/2, 1/2).
double signed_error(double t, double message) {
  double e = std::fmod(t - message + 2.0, 1.0);
  return e >= 0.5 ? e - 1.0 : e;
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

int run(uint32_t width, const std::string& path, uint32_t seed) {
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

  // Encryption shares one engine, so it runs here; only the gates run in
  // parallel.
  std::mt19937 bits(seed + 1);
  std::vector<Ciphertext> wire(width);
  std::vector<bool> bit(width);
  for (uint32_t i = 0; i < width; ++i) {
    bit[i] = (bits() & 1u) != 0;
    wire[i] = lwe_runtime.encrypt(bit[i] ? Torus(1u, 4u) : Torus(0u));
  }

  double predicted_stddev =
      std::sqrt(gate_output_variance<Lwe, Rlwe, Decomp, Kst>());
  std::ofstream out(path);
  out << "# predicted_stddev=" << predicted_stddev << '\n' << "gate,error\n";

  uint32_t threads = std::max(1u, std::thread::hardware_concurrency());
  std::cerr << "running " << kLayers * width << " gates on " << threads
            << " threads" << std::endl;
  Progress progress(kLayers * width);
  uint32_t wrong = 0;
  for (const GateKind& gate : kGates) {
    std::vector<Ciphertext> next(width);
    std::vector<std::thread> workers;
    for (uint32_t w = 0; w < threads; ++w) {
      workers.emplace_back([&, w] {
        for (uint32_t i = w; i < width; i += threads) {
          next[i] = gate.apply(wire[i], wire[(i + 1) % width], bk, ksk);
          progress.done_one();
        }
      });
    }
    for (auto& worker : workers) {
      worker.join();
    }

    std::vector<bool> next_bit(width);
    for (uint32_t i = 0; i < width; ++i) {
      next_bit[i] = gate.truth(bit[i], bit[(i + 1) % width]);
      double phase = static_cast<double>(lwe_runtime.decrypt(next[i]));
      double error = signed_error(phase, encode(next_bit[i]));
      out << gate.name << ',' << error << '\n';
      if (std::abs(error) >= 0.125) {
        ++wrong;
      }
    }
    wire = std::move(next);
    bit = std::move(next_bit);
  }

  std::cerr << "predicted stddev: " << predicted_stddev
            << "\nwrong outputs: " << wrong << '/' << kLayers * width << '\n';
  return 0;
}

}  // namespace

int main(int argc, char** argv) {
  if (argc < 3) {
    std::cerr << "usage: " << argv[0] << " <samples> <out.csv> [seed]\n";
    return 2;
  }
  auto samples = static_cast<uint32_t>(std::stoul(argv[1]));
  std::string path = argv[2];
  uint32_t seed = argc > 3 ? static_cast<uint32_t>(std::stoul(argv[3])) : 0;
  uint32_t width = std::max(2u, (samples + kLayers - 1) / kLayers);
  return run(width, path, seed);
}
