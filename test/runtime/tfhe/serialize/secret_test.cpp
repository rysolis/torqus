#include "torqus/serialize/secret.hpp"
#include <gtest/gtest.h>

#include <algorithm>
#include <cstddef>
#include <cstring>
#include <random>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

#include "torqus/algebra/utility/randomize.hpp"

#include "torqus/decryptor.hpp"
#include "torqus/encryptor.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/serialize.hpp"

using namespace torqus;

namespace {

using Lwe = lwe_params<tlwe_core_params<ModTorus<32>, 20>, noise_params<15>>;
using Rlwe =
    rlwe_params<trlwe_core_params<ModTorus<32>, 128>, noise_params<25>>;
using Decomp = dcp_params<256, 2>;
using Torus = Lwe::torus_type;
using Engine = std::mt19937;
using LweKey = SecretKey<Lwe>;
using RlweKey = SecretKey<ParamsPack<Rlwe, Decomp>>;

bool same_secret(const LweKey& a, const LweKey& b) {
  const auto* sa = a.buffer().shared().get();
  return std::equal(sa, sa + Lwe::n, b.buffer().shared().get());
}

template <typename Key>
std::string saved(const Key& key) {
  std::ostringstream oss(std::ios::binary);
  serialize::write_secret(oss, key);
  return std::move(oss).str();
}

template <typename Key>
Key loaded(const std::string& s) {
  std::istringstream iss(s, std::ios::binary);
  return serialize::read_secret<Key>(iss);
}

}  // namespace

TEST(SerializeSecretTest, StreamRoundtrip) {
  Engine eng(0);  // NOLINT(bugprone-random-generator-seed)
  LweKey key(eng);

  std::string s = saved(key);
  EXPECT_EQ(s.size(), serialize::serialized_secret_size<LweKey>());
  EXPECT_TRUE(same_secret(key, loaded<LweKey>(s)));
}

// Each element is a little-endian u32 0 or 1, and the span overloads
// produce and accept the same bytes as the stream ones.
TEST(SerializeSecretTest, SpanMatchesStreamEncoding) {
  Engine eng(0);  // NOLINT(bugprone-random-generator-seed)
  LweKey key(eng);

  std::vector<std::byte> buf(serialize::serialized_secret_size<LweKey>());
  serialize::write_secret(std::span<std::byte>(buf), key);

  std::string s = saved(key);
  ASSERT_EQ(buf.size(), s.size());
  EXPECT_EQ(std::memcmp(buf.data(), s.data(), s.size()), 0);
  const auto* secret = key.buffer().shared().get();
  for (std::size_t i = 0; i < Lwe::n; ++i) {
    EXPECT_EQ(buf[4 * i], static_cast<std::byte>(secret[i]));
    EXPECT_EQ(buf[(4 * i) + 1], std::byte{0});
    EXPECT_EQ(buf[(4 * i) + 2], std::byte{0});
    EXPECT_EQ(buf[(4 * i) + 3], std::byte{0});
  }

  auto back = serialize::read_secret<LweKey>(std::span<const std::byte>(buf));
  EXPECT_TRUE(same_secret(key, back));
}

TEST(SerializeSecretTest, RejectsElementOtherThanZeroOrOne) {
  Engine eng(0);  // NOLINT(bugprone-random-generator-seed)
  LweKey key(eng);

  std::string s = saved(key);
  s[std::size_t{4} * 3] = static_cast<char>(2);  // element [3]
  EXPECT_THROW(loaded<LweKey>(s), serialize::format_error);

  std::vector<std::byte> buf(s.size());
  std::memcpy(buf.data(), s.data(), s.size());
  EXPECT_THROW(
      (serialize::read_secret<LweKey>(std::span<const std::byte>(buf))),
      serialize::format_error);
}

TEST(SerializeSecretTest, RejectsWrongLength) {
  Engine eng(0);  // NOLINT(bugprone-random-generator-seed)
  LweKey key(eng);

  std::string s = saved(key);
  s.pop_back();
  EXPECT_THROW(loaded<LweKey>(s), serialize::format_error);

  std::vector<std::byte> buf(serialize::serialized_secret_size<LweKey>() - 1);
  EXPECT_THROW(
      (serialize::read_secret<LweKey>(std::span<const std::byte>(buf))),
      serialize::format_error);
  EXPECT_THROW(serialize::write_secret(std::span<std::byte>(buf), key),
               std::invalid_argument);
}

// A loaded SecretKey decrypts what the original encrypted, for both an Lwe-
// and an Rlwe-side secret.
TEST(SerializeSecretTest, LoadedKeyDecrypts) {
  Engine eng(0);  // NOLINT(bugprone-random-generator-seed)
  LweKey lwe(eng);
  RlweKey rlwe(eng);

  auto tlwe_ct = Encryptor(lwe, eng).encrypt(Torus(1u, 4u));
  auto pt = randomize<Poly<Torus, Rlwe::N>>(eng);
  auto trlwe_ct = Encryptor(rlwe, eng).encrypt(pt);

  auto lwe2 = loaded<LweKey>(saved(lwe));
  auto rlwe2 = loaded<RlweKey>(saved(rlwe));

  EXPECT_EQ(Decryptor(lwe2).decrypt(tlwe_ct), Decryptor(lwe).decrypt(tlwe_ct));
  EXPECT_EQ(serialize::to_bytes(Decryptor(rlwe2).decrypt(trlwe_ct)),
            serialize::to_bytes(Decryptor(rlwe).decrypt(trlwe_ct)));

  // ...and what it encrypts, the original decrypts.
  auto ct2 = Encryptor(lwe2, eng).encrypt(Torus(3u, 4u));
  EXPECT_EQ(Decryptor(lwe).decrypt(ct2), Decryptor(lwe2).decrypt(ct2));
}

// read_secret and serialized_secret_size take a SecretKey type, not a length.
template <typename Key>
concept readable_secret =
    requires(std::istream& is) { serialize::read_secret<Key>(is); };
static_assert(readable_secret<LweKey>);
static_assert(readable_secret<RlweKey>);
static_assert(!readable_secret<Lwe>);
static_assert(!readable_secret<detail::SecretBuffer<Lwe::n>>);

template <typename Key>
concept sizable_secret = requires { serialize::serialized_secret_size<Key>(); };
static_assert(serialize::serialized_secret_size<LweKey>() ==
              std::size_t{4} * Lwe::n);
static_assert(serialize::serialized_secret_size<RlweKey>() ==
              std::size_t{4} * Rlwe::N);
static_assert(!sizable_secret<Lwe>);
static_assert(!sizable_secret<detail::SecretBuffer<Lwe::n>>);

// The secret stays out of the Serde machinery, so to_bytes and every
// Transport reject it at compile time.
template <typename T>
concept has_serde = requires { serialize::Serde<T>::byte_size(); };
static_assert(!has_serde<LweKey>);
static_assert(!has_serde<detail::SecretBuffer<Lwe::n>>);
static_assert(has_serde<TLWE<Torus, 4>>);
