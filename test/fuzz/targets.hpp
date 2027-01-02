// The values the fuzzers decode, and how each one is read. Every target
// reads untrusted bytes the way a server reads what a client sent: anything
// but a valid encoding must end in serialize::format_error.
#ifndef TORQUS_TEST_FUZZ_TARGETS_HPP
#define TORQUS_TEST_FUZZ_TARGETS_HPP

#include <cstddef>
#include <cstdint>
#include <span>
#include <sstream>
#include <string>
#include <vector>

#include "torqus/key.hpp"
#include "torqus/serialize.hpp"
#include "torqus/serialize/envelope.hpp"
#include "torqus/serialize/secret.hpp"

#include "support/params.hpp"

namespace torqus::fuzz {

using Lwe = ToyParams::Lwe;
using Rlwe = ToyParams::Rlwe;
using Decomp = ToyParams::Decomp;
using Kst = ToyParams::Kst;
using Torus = Lwe::torus_type;
using rTorus = Rlwe::torus_type;

using Tlwe = TLWE<Torus, Lwe::n>;
using Trlwe = TRLWE<rTorus, Rlwe::N>;
using Trgsw = TRGSW<rTorus, Rlwe::N, Decomp::l>;
using Keys = EvalKey<Lwe, Rlwe, Decomp, Kst>;
using Bk = Keys::bootstrap_key_type;
using Ksk = Keys::key_switch_key_type;
using Pk = PublicKey<Tlwe, min_public_key_samples<Torus, Lwe::n>>;
using TlweVector = std::vector<Tlwe>;

// A secret key with the README's Lwe parameters.
using LweSecretKey = SecretKey<ProductionParams::Lwe>;

inline std::vector<std::byte> as_bytes(const uint8_t* data, std::size_t size) {
  const auto* begin = reinterpret_cast<const std::byte*>(data);
  return std::vector<std::byte>(begin, begin + size);
}

inline std::istringstream as_stream(const uint8_t* data, std::size_t size) {
  return std::istringstream(
      std::string(reinterpret_cast<const char*>(data), size), std::ios::binary);
}

template <typename T>
void from_bytes(const uint8_t* data, std::size_t size) {
  try {
    (void)serialize::from_bytes<T>(as_bytes(data, size));
  } catch (const serialize::format_error&) {
  }
}

template <typename T>
void read_enveloped(const uint8_t* data, std::size_t size) {
  std::istringstream is = as_stream(data, size);
  try {
    (void)serialize::read_enveloped<T>(is);
  } catch (const serialize::format_error&) {
  }
}

inline void read_secret_span(const uint8_t* data, std::size_t size) {
  try {
    (void)serialize::read_secret<LweSecretKey>(std::span<const std::byte>(
        reinterpret_cast<const std::byte*>(data), size));
  } catch (const serialize::format_error&) {
  }
}

inline void read_secret_stream(const uint8_t* data, std::size_t size) {
  std::istringstream is = as_stream(data, size);
  try {
    (void)serialize::read_secret<LweSecretKey>(is);
  } catch (const serialize::format_error&) {
  }
}

// One per fuzzer executable; test/fuzz/CMakeLists.txt picks one with
// TORQUS_FUZZ_TARGET.
inline void fuzz_tlwe(const uint8_t* d, std::size_t s) {
  from_bytes<Tlwe>(d, s);
}
inline void fuzz_trlwe(const uint8_t* d, std::size_t s) {
  from_bytes<Trlwe>(d, s);
}
inline void fuzz_trgsw(const uint8_t* d, std::size_t s) {
  from_bytes<Trgsw>(d, s);
}
inline void fuzz_bootstrap_key(const uint8_t* d, std::size_t s) {
  from_bytes<Bk>(d, s);
}
inline void fuzz_key_switch_key(const uint8_t* d, std::size_t s) {
  from_bytes<Ksk>(d, s);
}
inline void fuzz_public_key(const uint8_t* d, std::size_t s) {
  from_bytes<Pk>(d, s);
}
inline void fuzz_tlwe_vector(const uint8_t* d, std::size_t s) {
  from_bytes<TlweVector>(d, s);
}
inline void fuzz_enveloped_tlwe(const uint8_t* d, std::size_t s) {
  read_enveloped<Tlwe>(d, s);
}
inline void fuzz_secret_span(const uint8_t* d, std::size_t s) {
  read_secret_span(d, s);
}
inline void fuzz_secret_stream(const uint8_t* d, std::size_t s) {
  read_secret_stream(d, s);
}

}  // namespace torqus::fuzz

#endif  // TORQUS_TEST_FUZZ_TARGETS_HPP
