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

using Lwe = lwe_params<tlwe_core_params<ModTorus<32>, 20>>;
using Rlwe = rlwe_params<trlwe_core_params<ModTorus<32>, 128>>;
using Decomp = dcp_params<256, 2>;
using Torus = Lwe::torus_type;
using Engine = std::mt19937;
using LweKey = SecretKey<Lwe>;
using RlweKey = SecretKey<ParamsPack<Rlwe, Decomp>>;

template <uint32_t SecretLength>
bool same_secret(const SecretHolder<SecretLength>& a,
                 const SecretHolder<SecretLength>& b) {
  return std::equal(a.get(), a.get() + SecretLength, b.get());
}

template <uint32_t SecretLength>
std::string saved(const SecretHolder<SecretLength>& holder) {
  std::ostringstream oss(std::ios::binary);
  serialize::write_secret(oss, holder);
  return std::move(oss).str();
}

template <uint32_t SecretLength>
SecretHolder<SecretLength> loaded(const std::string& s) {
  std::istringstream iss(s, std::ios::binary);
  return serialize::read_secret<SecretLength>(iss);
}

}  // namespace

TEST(SerializeSecretTest, StreamRoundtrip) {
  Engine eng(0);  // NOLINT(bugprone-random-generator-seed)
  SecretHolder<Lwe::n> holder(eng);

  std::string s = saved(holder);
  EXPECT_EQ(s.size(), serialize::secret_size<Lwe::n>());
  EXPECT_TRUE(same_secret(holder, loaded<Lwe::n>(s)));
}

// Each element is a little-endian u32 0 or 1, and the span overloads
// produce and accept the same bytes as the stream ones.
TEST(SerializeSecretTest, SpanMatchesStreamEncoding) {
  Engine eng(0);  // NOLINT(bugprone-random-generator-seed)
  SecretHolder<Lwe::n> holder(eng);

  std::vector<std::byte> buf(serialize::secret_size<Lwe::n>());
  serialize::write_secret(std::span<std::byte>(buf), holder);

  std::string s = saved(holder);
  ASSERT_EQ(buf.size(), s.size());
  EXPECT_EQ(std::memcmp(buf.data(), s.data(), s.size()), 0);
  for (std::size_t i = 0; i < Lwe::n; ++i) {
    EXPECT_EQ(buf[4 * i], static_cast<std::byte>(holder.get()[i]));
    EXPECT_EQ(buf[(4 * i) + 1], std::byte{0});
    EXPECT_EQ(buf[(4 * i) + 2], std::byte{0});
    EXPECT_EQ(buf[(4 * i) + 3], std::byte{0});
  }

  auto back = serialize::read_secret<Lwe::n>(std::span<const std::byte>(buf));
  EXPECT_TRUE(same_secret(holder, back));
}

TEST(SerializeSecretTest, RejectsElementOtherThanZeroOrOne) {
  Engine eng(0);  // NOLINT(bugprone-random-generator-seed)
  SecretHolder<Lwe::n> holder(eng);

  std::string s = saved(holder);
  s[std::size_t{4} * 3] = static_cast<char>(2);  // element [3]
  EXPECT_THROW(loaded<Lwe::n>(s), serialize::format_error);

  std::vector<std::byte> buf(s.size());
  std::memcpy(buf.data(), s.data(), s.size());
  EXPECT_THROW(
      (serialize::read_secret<Lwe::n>(std::span<const std::byte>(buf))),
      serialize::format_error);
}

TEST(SerializeSecretTest, RejectsWrongLength) {
  Engine eng(0);  // NOLINT(bugprone-random-generator-seed)
  SecretHolder<Lwe::n> holder(eng);

  std::string s = saved(holder);
  s.pop_back();
  EXPECT_THROW(loaded<Lwe::n>(s), serialize::format_error);

  std::vector<std::byte> buf(serialize::secret_size<Lwe::n>() - 1);
  EXPECT_THROW(
      (serialize::read_secret<Lwe::n>(std::span<const std::byte>(buf))),
      serialize::format_error);
  EXPECT_THROW(serialize::write_secret(std::span<std::byte>(buf), holder),
               std::invalid_argument);
}

// A SecretKey made from a loaded secret decrypts what the original
// encrypted, for both an Lwe- and an Rlwe-side secret.
TEST(SerializeSecretTest, KeyFromLoadedSecretDecrypts) {
  Engine eng(0);  // NOLINT(bugprone-random-generator-seed)
  LweKey lwe(eng);
  RlweKey rlwe(eng);

  auto tlwe_ct = Encryptor(lwe, eng).encrypt(Torus(1u, 4u));
  auto pt = randomize<Poly<Torus, Rlwe::N>>(eng);
  auto trlwe_ct = Encryptor(rlwe, eng).encrypt(pt);

  LweKey lwe2(loaded<Lwe::n>(saved(lwe.holder())));
  RlweKey rlwe2(loaded<Rlwe::N>(saved(rlwe.holder())));

  EXPECT_EQ(Decryptor(lwe2).decrypt(tlwe_ct), Decryptor(lwe).decrypt(tlwe_ct));
  EXPECT_EQ(serialize::to_bytes(Decryptor(rlwe2).decrypt(trlwe_ct)),
            serialize::to_bytes(Decryptor(rlwe).decrypt(trlwe_ct)));

  // ...and what it encrypts, the original decrypts.
  auto ct2 = Encryptor(lwe2, eng).encrypt(Torus(3u, 4u));
  EXPECT_EQ(Decryptor(lwe).decrypt(ct2), Decryptor(lwe2).decrypt(ct2));
}

// The secret stays out of the Serde machinery, so to_bytes and every
// Transport reject it at compile time.
template <typename T>
concept has_serde = requires { serialize::Serde<T>::byte_size(); };
static_assert(!has_serde<SecretHolder<4>>);
static_assert(has_serde<TLWE<Torus, 4>>);
