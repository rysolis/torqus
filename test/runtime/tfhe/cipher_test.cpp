#include <gtest/gtest.h>

#include <memory>
#include <stdexcept>
#include <utility>

#include "torqus/cipher.hpp"
#include "torqus/decryptor.hpp"
#include "torqus/encryptor.hpp"
#include "torqus/evaluator.hpp"
#include "torqus/key_generation.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/utility/random_generator.hpp"

#include "support/params.hpp"

using namespace torqus;

namespace cipher_test {
// Real noise enabled -- ProductionParams is the README's parameter set,
// shared with torqus/gate/hom_and_test.cpp's own Context and
// binary_expansion_test.cpp's Context2.
using Lwe = ProductionParams::Lwe;
using Rlwe = ProductionParams::Rlwe;
using Decomp = ProductionParams::Decomp;
using Kst = ProductionParams::Kst;
}  // namespace cipher_test

class CipherTest : public ::testing::Test {
 protected:
  using Lwe = cipher_test::Lwe;
  using Rlwe = cipher_test::Rlwe;
  using Decomp = cipher_test::Decomp;
  using Kst = cipher_test::Kst;
  using Ciphertext = Cipher<Lwe>;
  using Torus = typename Lwe::torus_type;
  using Engine = RandomGenerator<std::mt19937>;

  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  Engine eng_{0};

  Keys<Lwe, Rlwe, Decomp, Kst> keys_ =
      generate_keys<Lwe, Rlwe, Decomp, Kst>(eng_);
  const SecretKey<Lwe>& secret_key_ = keys_.secret_key;
  Encryptor<SecretKey<Lwe>, Engine> encryptor_{secret_key_, eng_};
  Decryptor<Lwe> decryptor_{secret_key_};
  Evaluator<Lwe, Rlwe, Decomp, Kst> evaluator_{std::move(keys_.eval_key)};

  uint32_t tick(const Ciphertext& ct) {
    return Dial<4>(decryptor_.decrypt(ct)).index();
  }
};

// The Evaluator holds the EvalKey, so a gate takes only ciphertexts; its
// result decrypts and feeds the next gate as it is.
TEST_F(CipherTest, GateResultsChainAndDecrypt) {
  const Dial<4> one(true);
  const Dial<4> zero(false);
  Ciphertext a_ct = encryptor_.encrypt(one);
  Ciphertext b_ct = encryptor_.encrypt(one);
  Ciphertext c_ct = encryptor_.encrypt(zero);

  Ciphertext ab_ct = evaluator_.hom_and(a_ct, b_ct);
  EXPECT_EQ(tick(ab_ct), 1u);

  // (a AND b) AND c == false
  EXPECT_EQ(tick(evaluator_.hom_and(ab_ct, c_ct)), 0u);
}

TEST_F(CipherTest, HomOrHomAndNotHomXorAllWork) {
  const Dial<4> one(true);
  const Dial<4> zero(false);
  Ciphertext t_ct = encryptor_.encrypt(one);
  Ciphertext f_ct = encryptor_.encrypt(zero);

  EXPECT_EQ(tick(evaluator_.hom_or(t_ct, f_ct)), 1u);
  EXPECT_EQ(tick(evaluator_.hom_and_not(t_ct, f_ct)), 1u);
  EXPECT_EQ(tick(evaluator_.hom_xor(t_ct, f_ct)), 1u);
  EXPECT_EQ(tick(evaluator_.hom_xor(t_ct, t_ct)), 0u);
}

// Reslot<N, N> bootstraps a ciphertext back to fresh noise without changing
// its value -- the pure-refresh case of Reslot (see
// torqus/operation/bootstrap/reslot.hpp).
TEST_F(CipherTest, ReslotWithSameResolutionPreservesValue) {
  const Dial<4> one(true);
  const Dial<4> zero(false);

  EXPECT_EQ(tick(evaluator_.reslot<4, 4>(encryptor_.encrypt(one))), 1u);
  EXPECT_EQ(tick(evaluator_.reslot<4, 4>(encryptor_.encrypt(zero))), 0u);
}

// A ciphertext encrypted on a Dial<2> (ticks at 0 and 1/2) moved onto a
// Dial<4> (ticks at 0 and 1/4) -- the dial HomAnd/HomOr/HomAndNot/HomXor
// expect.
TEST_F(CipherTest, ReslotMovesValueToNewResolution) {
  const Dial<2> one(true);
  const Dial<2> zero(false);

  EXPECT_EQ(tick(evaluator_.reslot<2, 4>(encryptor_.encrypt(one))), 1u);
  EXPECT_EQ(tick(evaluator_.reslot<2, 4>(encryptor_.encrypt(zero))), 0u);
}

// OutResolution has no power-of-two constraint (only InResolution does, so
// scaling up to exactly 1/2 by repeated self-addition lands on an integer
// number of doublings) -- a Dial<4> (ticks at 0 and 1/4) moved onto a
// Dial<100> (ticks at 0 and 1/100) exercises that.
TEST_F(CipherTest, ReslotOutResolutionNeedNotBeAPowerOfTwo) {
  const Dial<4> one(true);
  const Dial<4> zero(false);

  Ciphertext t_resloted = evaluator_.reslot<4, 100>(encryptor_.encrypt(one));
  Ciphertext f_resloted = evaluator_.reslot<4, 100>(encryptor_.encrypt(zero));

  EXPECT_EQ(Dial<100>(decryptor_.decrypt(t_resloted)).index(), 1u);
  EXPECT_EQ(Dial<100>(decryptor_.decrypt(f_resloted)).index(), 0u);
}

// A PublicKey encrypts a Dial without ever touching the secret -- generated
// under secret_key_, its output still decrypts under that secret, and gates
// take it.
TEST_F(CipherTest, PublicKeyEncryptsADialWithoutTheSecret) {
  auto pk = generate_public_key<min_public_key_samples<Torus, Lwe::n>>(
      secret_key_, eng_);

  Encryptor public_encryptor(std::move(pk), eng_);

  const Dial<4> one(true);
  const Dial<4> zero(false);
  Ciphertext t_ct = public_encryptor.encrypt(one);
  Ciphertext f_ct = public_encryptor.encrypt(zero);

  EXPECT_EQ(tick(t_ct), 1u);
  EXPECT_EQ(tick(f_ct), 0u);
  EXPECT_EQ(tick(evaluator_.hom_and(t_ct, t_ct)), 1u);
  EXPECT_EQ(tick(evaluator_.hom_and(t_ct, f_ct)), 0u);
  EXPECT_EQ(tick(evaluator_.hom_xor(t_ct, f_ct)), 1u);
}

// Encryptors built from one shared_ptr, each with its own Engine, and copies
// of an Encryptor hold that PublicKey, not copies of it.
TEST_F(CipherTest, PublicKeyIsSharedBetweenEncryptors) {
  constexpr uint32_t samples = min_public_key_samples<Torus, Lwe::n>;
  auto pk = std::make_shared<const PublicKey<TLWE<Torus, Lwe::n>, samples>>(
      generate_public_key<samples>(secret_key_, eng_));
  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  Engine other_eng{1};

  Encryptor first(pk, eng_);
  Encryptor second(pk, other_eng);
  Encryptor copy = first;
  EXPECT_EQ(pk.use_count(), 4);

  EXPECT_EQ(tick(first.encrypt(Dial<4>(true))), 1u);
  EXPECT_EQ(tick(second.encrypt(Dial<4>(false))), 0u);
  EXPECT_EQ(tick(copy.encrypt(Dial<4>(true))), 1u);
}

TEST_F(CipherTest, PublicKeyEncryptorRejectsANullKey) {
  using Pk =
      PublicKey<TLWE<Torus, Lwe::n>, min_public_key_samples<Torus, Lwe::n>>;
  EXPECT_THROW((Encryptor<Pk, Engine>(std::shared_ptr<const Pk>{}, eng_)),
               std::invalid_argument);
}

// A one-hot expansion of two bits: only slot (b << 1 | a) is true.
TEST_F(CipherTest, BinaryExpansionThroughTheEvaluator) {
  const Dial<4> one(true);
  const Dial<4> zero(false);
  std::vector<Ciphertext> bits{encryptor_.encrypt(one),
                               encryptor_.encrypt(zero)};

  std::array<Ciphertext, 4> onehot = evaluator_.binary_expansion<4>(bits);

  for (uint32_t h = 0; h < 4; ++h) {
    EXPECT_EQ(tick(onehot[h]), h == 1 ? 1u : 0u);
  }
}

// binary_expansion<4> takes exactly two bits, and rejects any other count
// before running a gate.
TEST_F(CipherTest, BinaryExpansionRejectsAWrongNumberOfBits) {
  std::vector<Ciphertext> bits{encryptor_.encrypt(Dial<4>(true))};
  EXPECT_THROW(evaluator_.binary_expansion<4>(bits), std::invalid_argument);
}

// set_eval_key swaps the key: gates then run under the new one, so they
// work on ciphertexts encrypted under the matching secret key.
TEST_F(CipherTest, SetEvalKeySwapsTheKey) {
  auto keys = generate_keys<Lwe, Rlwe, Decomp, Kst>(eng_);
  Encryptor encryptor(keys.secret_key, eng_);
  Decryptor decryptor(keys.secret_key);
  evaluator_.set_eval_key(std::move(keys.eval_key));

  const Dial<4> one(true);
  Ciphertext ct =
      evaluator_.hom_and(encryptor.encrypt(one), encryptor.encrypt(one));

  EXPECT_EQ(Dial<4>(decryptor.decrypt(ct)).index(), 1u);
}

// Evaluators built from one shared_ptr share the EvalKey instead of copying
// it; a null one is rejected.
TEST_F(CipherTest, EvaluatorsShareOneEvalKey) {
  using EvalKeyType = EvalKey<Lwe, Rlwe, Decomp, Kst>;
  auto shared = std::make_shared<const EvalKeyType>(evaluator_.eval_key());
  Evaluator first(shared);
  Evaluator second(shared);

  EXPECT_EQ(&first.eval_key(), &second.eval_key());
  EXPECT_THROW(Evaluator(std::shared_ptr<const EvalKeyType>()),
               std::invalid_argument);
}
