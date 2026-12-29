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
// <samples> is rounded up to a multiple of kLayers, and to at least 12.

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

#include "torqus/decryptor.hpp"
#include "torqus/encryptor.hpp"
#include "torqus/gate.hpp"
#include "torqus/key_generation.hpp"
#include "torqus/operation.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/utility/analysis/variance_noise.hpp"
#include "torqus/utility/random_generator.hpp"

using namespace torqus;

namespace {

// The README's parameter set (test/support/params.hpp's
// ProductionParams). Edit here to inspect another set.
using Lwe = lwe_params<tlwe_core_params<ModTorus<32>, 750>, noise_params<16>>;
using Rlwe =
    rlwe_params<trlwe_core_params<ModTorus<32>, 1024>, noise_params<23>>;
using Decomp = dcp_params<32, 4>;
using Kst = kst_params<8, 4>;

using Torus = Lwe::torus_type;
constexpr uint32_t n = Lwe::n;
constexpr uint32_t N = Rlwe::N;

using Engine = RandomGenerator<std::mt19937>;
using Ciphertext = TLWE<Torus, n>;
using BootstrapKey =
    torqus::gate::HomAnd<Lwe, Rlwe, Decomp>::bootstrap_key_type;
using KeySwitchKeyType = KeySwitchKey<Torus, n, Kst::t, N>;

template <typename Gate>
Ciphertext apply(const Ciphertext& x, const Ciphertext& y,
                 const BootstrapKey& bk, const KeySwitchKeyType& ksk) {
  return torqus::leveled::KeySwitch<ExtractedLwe<Rlwe>, Lwe, Kst>::exec_impl(
      Gate::exec_impl(x, y, bk).tlwe(), ksk);
}

struct GateKind {
  const char* name;
  Ciphertext (*apply)(const Ciphertext&, const Ciphertext&, const BootstrapKey&,
                      const KeySwitchKeyType&);
  bool (*truth)(bool, bool);
  // Its bootstrap input: lhs/rhs coefficients squared and the margin.
  double lhs_coefficient_square;
  double rhs_coefficient_square;
  double margin;
  double predicted_log2_failure;
};

template <typename Gate>
GateKind kind(const char* name, bool (*truth)(bool, bool)) {
  using Shape = GateNoiseShape<Gate>;
  return {name,
          apply<Gate>,
          truth,
          Shape::lhs_coefficient_square,
          Shape::rhs_coefficient_square,
          Shape::margin,
          steady_state_gate_log2_failure_probability<Gate, Kst>()};
}

constexpr uint32_t kLayers = 4;
const GateKind kGates[kLayers] = {
    kind<torqus::gate::HomAnd<Lwe, Rlwe, Decomp>>(
        "and", [](bool a, bool b) { return a && b; }),
    kind<torqus::gate::HomOr<Lwe, Rlwe, Decomp>>(
        "or", [](bool a, bool b) { return a || b; }),
    kind<torqus::gate::HomAndNot<Lwe, Rlwe, Decomp>>(
        "and_not", [](bool a, bool b) { return a && !b; }),
    kind<torqus::gate::HomXor<Lwe, Rlwe, Decomp>>(
        "xor", [](bool a, bool b) { return a != b; }),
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
  SecretKey<Lwe> lwe_key(eng);
  Encryptor<SecretKey<Lwe>, Engine> lwe_encryptor(lwe_key, eng);
  Decryptor<Lwe> lwe_decryptor(lwe_key);
  SecretKey<ParamsPack<Rlwe, Decomp>> rlwe_key(eng);
  auto bk = generate_bootstrap_key<Lwe, Rlwe, Decomp>(lwe_key, rlwe_key, eng);
  auto ksk = generate_key_switch_key<ExtractedLwe<Rlwe>, Lwe, Kst>(
      rlwe_key, lwe_key, eng);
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
    wire[i] = lwe_encryptor.encrypt(bit[i] ? Torus(1u, 4u) : Torus(0u));
  }

  double predicted_stddev =
      std::sqrt(gate_output_variance<Lwe, Rlwe, Decomp, Kst>());
  std::ofstream out(path);
  out.precision(9);
  out << "# torus_bits=" << Torus::qbit << '\n'
      << "# n=" << n << '\n'
      << "# lwe_alpha_log2=" << std::log2(alpha_of<Lwe>::value) << '\n'
      << "# N=" << N << '\n'
      << "# rlwe_alpha_log2=" << std::log2(alpha_of<Rlwe>::value) << '\n'
      << "# Bg=" << Decomp::B << '\n'
      << "# l=" << Decomp::l << '\n'
      << "# K=" << Kst::K << '\n'
      << "# t=" << Kst::t << '\n'
      << "# predicted_stddev=" << predicted_stddev << '\n'
      << "# modswitch_variance=" << modswitch_variance<Lwe, Rlwe>() << '\n';
  for (const GateKind& gate : kGates) {
    out << "# " << gate.name
        << ".lhs_coefficient_square=" << gate.lhs_coefficient_square << '\n'
        << "# " << gate.name
        << ".rhs_coefficient_square=" << gate.rhs_coefficient_square << '\n'
        << "# " << gate.name << ".margin=" << gate.margin << '\n'
        << "# " << gate.name
        << ".predicted_log2_failure=" << gate.predicted_log2_failure << '\n';
  }
  out << "gate,error\n";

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
      double phase = static_cast<double>(lwe_decryptor.decrypt(next[i]));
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
  // With 2, gate 1 takes gate 0's inputs swapped: AND and OR then give two
  // equal outputs, and the next layer's inputs cancel.
  uint32_t width = std::max(3u, (samples + kLayers - 1) / kLayers);
  return run(width, path, seed);
}
