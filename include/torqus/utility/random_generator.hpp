// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_UTILITY_RANDOM_GENERATOR_HPP
#define TORQUS_UTILITY_RANDOM_GENERATOR_HPP

#include <array>
#include <bit>
#include <concepts>
#include <cstddef>
#include <cstdint>
#include <limits>
#include <random>

namespace torqus {

template <typename Engine>
struct RandomGenerator : public Engine {
 public:
  RandomGenerator() : Engine(std::random_device{}()) {}
  explicit RandomGenerator(typename Engine::result_type seed) : Engine(seed) {}
};

// The ChaCha20 keystream (RFC 8439) as a std::uniform_random_bit_generator,
// keyed with 256 bits from std::random_device, i.e. the OS CSPRNG (Linux
// getrandom(2)/urandom, macOS/BSD arc4random, Windows BCryptGenRandom).
// This is how FHE libraries draw key and noise randomness: one OS seed
// expanded by a cryptographic PRNG (SEAL: BLAKE2/SHAKE256, OpenFHE:
// BLAKE2), since asking the OS for every 32-bit sample makes key generation
// several times slower on Linux.
//
// Words 12-13 of the ChaCha state hold a 64-bit block counter and words
// 14-15 a 64-bit stream id, as in Bernstein's original ChaCha, so the
// keystream does not run out. Each operator() returns the next keystream
// word read as little-endian.
//
// Not copyable, so two engines can't silently share a stream: LWE noise
// drawn twice from the same stream is a broken encryption. A moved-from
// engine draws a fresh key from the OS before its next output.
class ChaCha20Engine {
 public:
  using result_type = uint32_t;
  using key_type = std::array<uint32_t, 8>;

  static constexpr result_type min() { return 0; }
  static constexpr result_type max() {
    return std::numeric_limits<result_type>::max();
  }

  // Keyed from the OS on the first output.
  ChaCha20Engine() noexcept = default;

  // A fixed key, for reproducing a stream (tests); key words are the
  // RFC 8439 key bytes read as little-endian.
  explicit ChaCha20Engine(const key_type& key, uint64_t stream = 0) noexcept {
    set_key(key, stream);
  }

  ChaCha20Engine(const ChaCha20Engine&) = delete;
  ChaCha20Engine& operator=(const ChaCha20Engine&) = delete;

  ChaCha20Engine(ChaCha20Engine&& other) noexcept
      : state_(other.state_),
        block_(other.block_),
        index_(other.index_),
        keyed_(other.keyed_) {
    other.forget();
  }

  ChaCha20Engine& operator=(ChaCha20Engine&& other) noexcept {
    if (this != &other) {
      state_ = other.state_;
      block_ = other.block_;
      index_ = other.index_;
      keyed_ = other.keyed_;
      other.forget();
    }
    return *this;
  }

  ~ChaCha20Engine() { wipe(); }

  result_type operator()() {
    if (index_ == block_.size()) {
      refill();
    }
    return block_[index_++];
  }

 private:
  static constexpr std::array<uint32_t, 4> sigma = {0x61707865u, 0x3320646eu,
                                                    0x79622d32u, 0x6b206574u};

  static_assert(std::random_device::min() == 0 &&
                    std::random_device::max() ==
                        std::numeric_limits<uint32_t>::max(),
                "std::random_device must produce full 32-bit words");

  void set_key(const key_type& key, uint64_t stream) noexcept {
    for (size_t i = 0; i < 4; ++i) {
      state_[i] = sigma[i];
    }
    for (size_t i = 0; i < 8; ++i) {
      state_[4 + i] = key[i];
    }
    state_[12] = 0;
    state_[13] = 0;
    state_[14] = static_cast<uint32_t>(stream);
    state_[15] = static_cast<uint32_t>(stream >> 32);
    index_ = block_.size();
    keyed_ = true;
  }

  static void quarter_round(std::array<uint32_t, 16>& x, size_t a, size_t b,
                            size_t c, size_t d) noexcept {
    x[a] += x[b];
    x[d] = std::rotl(x[d] ^ x[a], 16);
    x[c] += x[d];
    x[b] = std::rotl(x[b] ^ x[c], 12);
    x[a] += x[b];
    x[d] = std::rotl(x[d] ^ x[a], 8);
    x[c] += x[d];
    x[b] = std::rotl(x[b] ^ x[c], 7);
  }

  void refill() {
    if (!keyed_) {
      std::random_device os;
      key_type key;
      for (auto& word : key) {
        word = os();
      }
      set_key(key, 0);
      volatile uint32_t* zeroing = key.data();
      for (size_t i = 0; i < key.size(); ++i) {
        zeroing[i] = 0;
      }
    }
    block_ = state_;
    for (int round = 0; round < 10; ++round) {
      quarter_round(block_, 0, 4, 8, 12);
      quarter_round(block_, 1, 5, 9, 13);
      quarter_round(block_, 2, 6, 10, 14);
      quarter_round(block_, 3, 7, 11, 15);
      quarter_round(block_, 0, 5, 10, 15);
      quarter_round(block_, 1, 6, 11, 12);
      quarter_round(block_, 2, 7, 8, 13);
      quarter_round(block_, 3, 4, 9, 14);
    }
    for (size_t i = 0; i < block_.size(); ++i) {
      block_[i] += state_[i];
    }
    if (++state_[12] == 0) {
      ++state_[13];
    }
    index_ = 0;
  }

  void wipe() noexcept {
    volatile uint32_t* state = state_.data();
    volatile uint32_t* block = block_.data();
    for (size_t i = 0; i < state_.size(); ++i) {
      state[i] = 0;
      block[i] = 0;
    }
  }

  void forget() noexcept {
    wipe();
    index_ = block_.size();
    keyed_ = false;
  }

  std::array<uint32_t, 16> state_{};
  std::array<uint32_t, 16> block_{};
  size_t index_ = 16;
  bool keyed_ = false;
};

static_assert(std::uniform_random_bit_generator<ChaCha20Engine>);

// The engine for real key and noise generation. RandomGenerator<std::mt19937>
// above is for tests only, for its fixed, reproducible seed: std::mt19937 is
// not cryptographically secure, since its full internal state is
// recoverable from ~624 successive 32-bit outputs, after which secret bits
// and noise become predictable.
//
//   SecureRandomEngine rng;
//   auto [secret_key, eval_key] = generate_keys<Lwe, Rlwe, Decomp, Kst>(rng);
//   Encryptor encryptor(secret_key, rng);
using SecureRandomEngine = ChaCha20Engine;

}  // namespace torqus

#endif  // TORQUS_UTILITY_RANDOM_GENERATOR_HPP
