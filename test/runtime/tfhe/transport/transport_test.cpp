#include "torqus/transport.hpp"
#include <gtest/gtest.h>

#include <algorithm>
#include <random>
#include <type_traits>

#include "torqus/primitive/torus.hpp"

#include "torqus/decryptor.hpp"
#include "torqus/encryptor.hpp"
#include "torqus/key_generation.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/utility/random_generator.hpp"

#include "support/params.hpp"

using namespace torqus;

namespace {

using Lwe = lwe_params<tlwe_core_params<ModTorus<16>, 4>, zero_noise>;
using Torus = Lwe::torus_type;
using Engine = RandomGenerator<std::mt19937>;
using LweEncryptor = Encryptor<SecretKey<Lwe>, Engine>;

}  // namespace

template <typename Transport>
class TransportTest : public ::testing::Test {
 protected:
  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  RandomGenerator<std::mt19937> eng_{0};
};

using Transports =
    ::testing::Types<DirectTransport, SerializedTransport, EnvelopedTransport>;
TYPED_TEST_SUITE(TransportTest, Transports);

// A value handed across any Transport decrypts to what was encrypted.
TYPED_TEST(TransportTest, CiphertextRoundtrip) {
  SecretKey<Lwe> secret_key(this->eng_);
  LweEncryptor encryptor(secret_key, this->eng_);
  Decryptor decryptor(secret_key);
  auto ct = encryptor.encrypt(Torus(1u, 2u));
  using Ct = decltype(ct);

  typename TypeParam::template wire_type<Ct> wire = TypeParam::send(ct);
  Ct back = TypeParam::template receive<Ct>(wire);

  EXPECT_EQ(decryptor.decrypt(back), Torus(1u, 2u));
}

TYPED_TEST(TransportTest, PublicKeyRoundtrip) {
  SecretKey<Lwe> secret_key(this->eng_);
  auto pk = generate_public_key<min_public_key_samples<Torus, Lwe::n>>(
      secret_key, this->eng_);
  using Pk = decltype(pk);

  Pk back = TypeParam::template receive<Pk>(TypeParam::send(pk));
  EXPECT_EQ(serialize::to_bytes(back), serialize::to_bytes(pk));
}

// A variable-length value goes through SerializedTransport as is; the
// envelope needs a fixed-length type, so EnvelopedTransport doesn't apply.
TEST(SerializedTransportTest, StdVectorOfCiphertextsRoundtrip) {
  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  RandomGenerator<std::mt19937> eng{0};
  SecretKey<Lwe> secret_key(eng);
  LweEncryptor encryptor(secret_key, eng);
  Decryptor decryptor(secret_key);
  std::vector<TLWE<Torus, Lwe::n>> cts{encryptor.encrypt(Torus(1u, 2u)),
                                       encryptor.encrypt(Torus(0u))};
  using Cts = decltype(cts);

  Cts back = SerializedTransport::receive<Cts>(SerializedTransport::send(cts));

  ASSERT_EQ(back.size(), 2u);
  EXPECT_EQ(decryptor.decrypt(back[0]), Torus(1u, 2u));
  EXPECT_EQ(decryptor.decrypt(back[1]), Torus(0u));
}

static_assert(std::is_same_v<SerializedTransport::wire_type<int>,
                             std::vector<std::byte>>);
static_assert(
    std::is_same_v<EnvelopedTransport::wire_type<int>, std::vector<std::byte>>);

// EnvelopedTransport's wire bytes are the envelope; SerializedTransport's
// are the raw format.
TEST(EnvelopedTransportTest, WireIsEnvelopeAroundRawFormat) {
  TLWE<Torus, Lwe::n> ct;
  auto raw = SerializedTransport::send(ct);
  auto env = EnvelopedTransport::send(ct);

  EXPECT_EQ(env, serialize::to_bytes_enveloped(ct));
  EXPECT_EQ(env.size(), serialize::enveloped_size<decltype(ct)>());
  ASSERT_GT(env.size(), raw.size());
  EXPECT_TRUE(std::equal(raw.rbegin(), raw.rend(), env.rbegin()));
}

// Same length, different QBit: SerializedTransport can't tell, while
// EnvelopedTransport rejects it.
TEST(EnvelopedTransportTest, RejectsBytesSentAsAnotherType) {
  TLWE<ModTorus<32, uint32_t>, 8> ct;
  using Other = TLWE<ModTorus<16, uint32_t>, 8>;

  EXPECT_NO_THROW(
      SerializedTransport::receive<Other>(SerializedTransport::send(ct)));
  EXPECT_THROW(EnvelopedTransport::receive<Other>(EnvelopedTransport::send(ct)),
               serialize::format_error);
}

TEST(EnvelopedTransportTest, RejectsRawAndTruncatedBytes) {
  TLWE<Torus, Lwe::n> ct;
  using Ct = decltype(ct);

  EXPECT_THROW(EnvelopedTransport::receive<Ct>(SerializedTransport::send(ct)),
               serialize::format_error);

  auto env = EnvelopedTransport::send(ct);
  env.pop_back();
  EXPECT_THROW(EnvelopedTransport::receive<Ct>(env), serialize::format_error);
}
