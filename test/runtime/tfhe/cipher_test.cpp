#include <gtest/gtest.h>

#include "tfhe/cipher.hpp"
#include "tfhe/circuit/reslot.hpp"
#include "tfhe/decryptor.hpp"
#include "tfhe/encryptor.hpp"
#include "tfhe/gate/hom_and.hpp"
#include "tfhe/gate/hom_and_not.hpp"
#include "tfhe/gate/hom_or.hpp"
#include "tfhe/gate/hom_xor.hpp"
#include "tfhe/key_generation.hpp"
#include "tfhe/params.hpp"
#include "tfhe/secret_key.hpp"
#include "tfhe/utility/random_generator.hpp"

#include "support/params.hpp"

namespace cipher_test {
// Real noise enabled -- ProductionParams is the README's documented
// 128-bit row, shared with tfhe/gate/hom_and_test.cpp's own Context and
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

  using And = tfhe::gate::HomAnd<Lwe, Rlwe, Decomp>;
  using Or = tfhe::gate::HomOr<Lwe, Rlwe, Decomp>;
  using AndNot = tfhe::gate::HomAndNot<Lwe, Rlwe, Decomp>;
  using Xor = tfhe::gate::HomXor<Lwe, Rlwe, Decomp>;

  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  Engine eng_{0};

  Keys<Lwe, Rlwe, Decomp, Kst> keys_ =
      generate_keys<Lwe, Rlwe, Decomp, Kst>(eng_);
  const SecretKey<Lwe>& secret_key_ = keys_.secret_key;
  const EvalKey<Lwe, Rlwe, Decomp, Kst>& eval_key_ = keys_.eval_key;
  Encryptor<SecretKey<Lwe>, Engine> encryptor_{secret_key_, eng_};
  Decryptor<Lwe> decryptor_{secret_key_};

  uint32_t tick(const Ciphertext& ct) {
    return Dial<4>(decryptor_.decrypt(ct)).index();
  }

  template <uint32_t InResolution, uint32_t OutResolution>
  Ciphertext reslot(const Ciphertext& ct) const {
    return tfhe::circuit::Reslot<InResolution, OutResolution, Lwe, Rlwe, Decomp,
                                 Kst>(eval_key_)
        .exec(ct);
  }
};

// A gate takes Lwe-shaped ciphertexts and returns one, so its result
// decrypts and feeds the next gate as it is.
TEST_F(CipherTest, GateResultsChainAndDecrypt) {
  const Dial<4> one(true);
  const Dial<4> zero(false);
  Ciphertext a_ct = encryptor_.encrypt(one);
  Ciphertext b_ct = encryptor_.encrypt(one);
  Ciphertext c_ct = encryptor_.encrypt(zero);

  Ciphertext ab_ct = And::exec(a_ct, b_ct, eval_key_);
  EXPECT_EQ(tick(ab_ct), 1u);

  // (a AND b) AND c == false
  EXPECT_EQ(tick(And::exec(ab_ct, c_ct, eval_key_)), 0u);
}

TEST_F(CipherTest, HomOrHomAndNotHomXorAllWork) {
  const Dial<4> one(true);
  const Dial<4> zero(false);
  Ciphertext t_ct = encryptor_.encrypt(one);
  Ciphertext f_ct = encryptor_.encrypt(zero);

  EXPECT_EQ(tick(Or::exec(t_ct, f_ct, eval_key_)), 1u);
  EXPECT_EQ(tick(AndNot::exec(t_ct, f_ct, eval_key_)), 1u);
  EXPECT_EQ(tick(Xor::exec(t_ct, f_ct, eval_key_)), 1u);
  EXPECT_EQ(tick(Xor::exec(t_ct, t_ct, eval_key_)), 0u);
}

// Reslot<N, N> bootstraps a ciphertext back to fresh noise without changing
// its value -- the pure-refresh case of Reslot (see
// tfhe/operation/bootstrap/reslot.hpp).
TEST_F(CipherTest, ReslotWithSameResolutionPreservesValue) {
  const Dial<4> one(true);
  const Dial<4> zero(false);

  EXPECT_EQ(tick(reslot<4, 4>(encryptor_.encrypt(one))), 1u);
  EXPECT_EQ(tick(reslot<4, 4>(encryptor_.encrypt(zero))), 0u);
}

// A ciphertext encrypted on a Dial<2> (ticks at 0 and 1/2) moved onto a
// Dial<4> (ticks at 0 and 1/4) -- the dial HomAnd/HomOr/HomAndNot/HomXor
// expect.
TEST_F(CipherTest, ReslotMovesValueToNewResolution) {
  const Dial<2> one(true);
  const Dial<2> zero(false);

  EXPECT_EQ(tick(reslot<2, 4>(encryptor_.encrypt(one))), 1u);
  EXPECT_EQ(tick(reslot<2, 4>(encryptor_.encrypt(zero))), 0u);
}

// OutResolution has no power-of-two constraint (only InResolution does, so
// scaling up to exactly 1/2 by repeated self-addition lands on an integer
// number of doublings) -- a Dial<4> (ticks at 0 and 1/4) moved onto a
// Dial<100> (ticks at 0 and 1/100) exercises that.
TEST_F(CipherTest, ReslotOutResolutionNeedNotBeAPowerOfTwo) {
  const Dial<4> one(true);
  const Dial<4> zero(false);

  Ciphertext t_resloted = reslot<4, 100>(encryptor_.encrypt(one));
  Ciphertext f_resloted = reslot<4, 100>(encryptor_.encrypt(zero));

  EXPECT_EQ(Dial<100>(decryptor_.decrypt(t_resloted)).index(), 1u);
  EXPECT_EQ(Dial<100>(decryptor_.decrypt(f_resloted)).index(), 0u);
}

// A PublicKey encrypts a Dial without ever touching the secret -- generated
// under secret_key_, its output still decrypts under that secret.
TEST_F(CipherTest, PublicKeyEncryptsADialWithoutTheSecret) {
  static constexpr uint32_t kPkSamples = 8;
  const auto pk = generate_public_key<Torus, kPkSamples>(secret_key_, eng_);

  Encryptor public_encryptor(pk, eng_);

  const Dial<4> one(true);
  const Dial<4> zero(false);
  Ciphertext t_ct = public_encryptor.encrypt(one);
  Ciphertext f_ct = public_encryptor.encrypt(zero);

  EXPECT_EQ(tick(t_ct), 1u);
  EXPECT_EQ(tick(f_ct), 0u);
}
