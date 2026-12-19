#include <gtest/gtest.h>

#include "tfhe/cipher.hpp"
#include "tfhe/circuit/reslot.hpp"
#include "tfhe/gate/hom_and.hpp"
#include "tfhe/gate/hom_and_not.hpp"
#include "tfhe/gate/hom_or.hpp"
#include "tfhe/gate/hom_xor.hpp"
#include "tfhe/params.hpp"
#include "tfhe/public_runtime.hpp"
#include "tfhe/runtime.hpp"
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
  using Ciphertext = Cipher<Lwe, Rlwe>;
  using Decomp = cipher_test::Decomp;
  using Kst = cipher_test::Kst;

  using rTorus = typename Rlwe::torus_type;
  static constexpr uint32_t N = Rlwe::N;
  using Torus = typename Lwe::torus_type;
  static constexpr uint32_t n = Lwe::n;
  static constexpr uint32_t l = Decomp::l;
  static constexpr uint32_t t = Kst::t;

  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  RandomGenerator<std::mt19937> eng_{0};

  Runtime<Lwe, RandomGenerator<std::mt19937>> lwe_runtime_;
  Runtime<ParamsPack<Rlwe, Decomp>, RandomGenerator<std::mt19937>>
      rlwe_runtime_;

  BootstrapKey<rTorus, N, l, n> bk_;
  KeySwitchKey<Torus, n, t, N> ksk_;

  void SetUp() override {
    lwe_runtime_ = Runtime<Lwe, RandomGenerator<std::mt19937>>(eng_);
    rlwe_runtime_ =
        Runtime<ParamsPack<Rlwe, Decomp>, RandomGenerator<std::mt19937>>(eng_);

    bk_ = rlwe_runtime_.template generate_bootstrap_key<Lwe, Rlwe, Decomp>(
        lwe_runtime_.secret());
    ksk_ = lwe_runtime_
               .template generate_key_switch_key<ExtractedLwe<Rlwe>, Lwe, Kst>(
                   rlwe_runtime_.secret());
  }

  // Converts bit in place to Lwe-shaped via KeySwitch -- a no-op if
  // already is_ready().
  void materialize(Ciphertext& bit) const {
    bit.template materialize<Kst>(ksk_);
  }

  // Materializes a copy of bit and decrypts it under lwe_runtime_'s secret.
  Torus decrypt(Ciphertext bit) {
    materialize(bit);
    return lwe_runtime_.decrypt(bit.ready());
  }

  // Thin Cipher-in/Cipher-out adapters over tfhe::gate::Hom* -- gate::HomAnd
  // et al. already do the actual work as static exec_impl calls, so these
  // just extract .ready() and rewrap the (Rlwe-shaped) result as Cipher.
  Ciphertext and_(const Ciphertext& lhs, const Ciphertext& rhs) const {
    return Ciphertext(tfhe::gate::HomAnd<Lwe, Rlwe, Decomp>::exec_impl(
        lhs.ready(), rhs.ready(), bk_));
  }
  Ciphertext or_(const Ciphertext& lhs, const Ciphertext& rhs) const {
    return Ciphertext(tfhe::gate::HomOr<Lwe, Rlwe, Decomp>::exec_impl(
        lhs.ready(), rhs.ready(), bk_));
  }
  Ciphertext and_not_(const Ciphertext& lhs, const Ciphertext& rhs) const {
    return Ciphertext(tfhe::gate::HomAndNot<Lwe, Rlwe, Decomp>::exec_impl(
        lhs.ready(), rhs.ready(), bk_));
  }
  Ciphertext xor_(const Ciphertext& lhs, const Ciphertext& rhs) const {
    return Ciphertext(tfhe::gate::HomXor<Lwe, Rlwe, Decomp>::exec_impl(
        lhs.ready(), rhs.ready(), bk_));
  }

  // A caller needing several (InResolution, OutResolution) pairs -- like
  // these tests -- builds one tfhe::circuit::Reslot per pair, same as
  // holding several parameter sets for the Hom* adapters above.
  template <uint32_t InResolution, uint32_t OutResolution>
  Ciphertext reslot(const Ciphertext& bit) const {
    return tfhe::circuit::Reslot<InResolution, OutResolution, Lwe, Rlwe, Decomp,
                                 Kst>(bk_, ksk_)
        .exec(bit);
  }
};

// A freshly-encrypted Cipher starts out Lwe-shaped.
TEST_F(CipherTest, FreshlyEncryptedBitIsReady) {
  const Dial<4> one(true);
  Ciphertext a_ct = lwe_runtime_.encrypt(one);

  EXPECT_TRUE(a_ct.is_ready());
}

// hom_and's result is Rlwe-shaped -- exactly what every tfhe/gate/Hom*
// returns -- until something materializes it back down.
TEST_F(CipherTest, GateResultIsNotReady) {
  const Dial<4> one(true);
  Ciphertext a_ct = lwe_runtime_.encrypt(one);
  Ciphertext b_ct = lwe_runtime_.encrypt(one);

  Ciphertext result_ct = and_(a_ct, b_ct);

  EXPECT_FALSE(result_ct.is_ready());
  EXPECT_EQ(Dial<4>(decrypt(result_ct)).index(), one.index());
}

// materialize() is how a caller normalizes a Cipher back to
// Lwe-shaped -- HomAnd/HomOr/HomAndNot/HomXor never do this on their own.
TEST_F(CipherTest, ExplicitMaterializeMakesItReady) {
  const Dial<4> one(true);
  Ciphertext a_ct = lwe_runtime_.encrypt(one);
  Ciphertext b_ct = lwe_runtime_.encrypt(one);

  Ciphertext result_ct = and_(a_ct, b_ct);
  materialize(result_ct);

  EXPECT_TRUE(result_ct.is_ready());
  EXPECT_EQ(Dial<4>(lwe_runtime_.decrypt(result_ct.ready())).index(),
            one.index());

  // A second call is a harmless no-op.
  materialize(result_ct);
  EXPECT_TRUE(result_ct.is_ready());
}

// Reslot<N, N> bootstraps a Cipher back to fresh noise without changing
// its value -- the pure-refresh case of Reslot (see
// tfhe/operation/bootstrap/reslot.hpp).
TEST_F(CipherTest, ReslotWithSameResolutionPreservesValue) {
  const Dial<4> one(true);
  const Dial<4> zero(false);
  Ciphertext t_ct = lwe_runtime_.encrypt(one);
  Ciphertext f_ct = lwe_runtime_.encrypt(zero);

  Ciphertext t_refreshed = reslot<4, 4>(t_ct);
  Ciphertext f_refreshed = reslot<4, 4>(f_ct);

  EXPECT_FALSE(t_refreshed.is_ready());
  EXPECT_EQ(Dial<4>(decrypt(t_refreshed)).index(), one.index());
  EXPECT_EQ(Dial<4>(decrypt(f_refreshed)).index(), zero.index());
}

// A Cipher encrypted on a Dial<2> (ticks at 0 and 1/2) moved onto a Dial<4>
// (ticks at 0 and 1/4) -- the dial HomAnd/HomOr/HomAndNot/HomXor expect.
TEST_F(CipherTest, ReslotMovesValueToNewResolution) {
  const Dial<2> one(true);
  const Dial<2> zero(false);
  Ciphertext t_ct = lwe_runtime_.encrypt(one);
  Ciphertext f_ct = lwe_runtime_.encrypt(zero);

  Ciphertext t_resloted = reslot<2, 4>(t_ct);
  Ciphertext f_resloted = reslot<2, 4>(f_ct);

  EXPECT_EQ(Dial<4>(decrypt(t_resloted)).index(), 1u);
  EXPECT_EQ(Dial<4>(decrypt(f_resloted)).index(), 0u);
}

// OutResolution has no power-of-two constraint (only InResolution does, so
// scaling up to exactly 1/2 by repeated self-addition lands on an integer
// number of doublings) -- a Dial<4> (ticks at 0 and 1/4) moved onto a
// Dial<100> (ticks at 0 and 1/100) exercises that.
TEST_F(CipherTest, ReslotOutResolutionNeedNotBeAPowerOfTwo) {
  const Dial<4> one(true);
  const Dial<4> zero(false);
  Ciphertext t_ct = lwe_runtime_.encrypt(one);
  Ciphertext f_ct = lwe_runtime_.encrypt(zero);

  Ciphertext t_resloted = reslot<4, 100>(t_ct);
  Ciphertext f_resloted = reslot<4, 100>(f_ct);

  // Dial<100>'s ticks 0/1 are at 0 and 1/100 -- the same true/false as
  // Dial<4>'s ticks 0/1, just on a finer dial.
  EXPECT_EQ(Dial<100>(decrypt(t_resloted)).index(), 1u);
  EXPECT_EQ(Dial<100>(decrypt(f_resloted)).index(), 0u);
}

TEST_F(CipherTest, HomOrHomAndNotHomXorAllWork) {
  const Dial<4> one(true);
  const Dial<4> zero(false);
  Ciphertext t_ct = lwe_runtime_.encrypt(one);
  Ciphertext f_ct = lwe_runtime_.encrypt(zero);

  EXPECT_EQ(Dial<4>(decrypt(or_(t_ct, f_ct))).index(), one.index());
  EXPECT_EQ(Dial<4>(decrypt(and_not_(t_ct, f_ct))).index(), one.index());
  EXPECT_EQ(Dial<4>(decrypt(xor_(t_ct, f_ct))).index(), one.index());
}

// A PublicRuntime encrypts a Dial without ever touching the secret -- built
// from a PublicKey generated under lwe_runtime_'s own secret, its output
// still decrypts under that secret.
TEST_F(CipherTest, PublicRuntimeEncryptsADialWithoutTheSecret) {
  static constexpr uint32_t kPkSamples = 8;
  PublicKey<TLWE<typename Lwe::torus_type, Lwe::n>, kPkSamples> pk =
      lwe_runtime_
          .template generate_public_key<typename Lwe::torus_type, kPkSamples>();
  PublicRuntime<Lwe, RandomGenerator<std::mt19937>, kPkSamples> pub(pk, eng_);

  const Dial<4> one(true);
  const Dial<4> zero(false);
  Ciphertext t_ct = pub.encrypt(one);
  Ciphertext f_ct = pub.encrypt(zero);

  EXPECT_TRUE(t_ct.is_ready());
  EXPECT_EQ(Dial<4>(decrypt(t_ct)).index(), one.index());
  EXPECT_EQ(Dial<4>(decrypt(f_ct)).index(), zero.index());
}

// HomAnd/HomOr/HomAndNot/HomXor require both operands already Lwe-shaped --
// chaining a gate's own (Rlwe-shaped) output into another gate call needs an
// explicit materialize() first.
TEST_F(CipherTest, ChainingTwoGatesNeedsExplicitMaterialize) {
  const Dial<4> one(true);
  const Dial<4> zero(false);
  Ciphertext a_ct = lwe_runtime_.encrypt(one);
  Ciphertext b_ct = lwe_runtime_.encrypt(one);
  Ciphertext c_ct = lwe_runtime_.encrypt(zero);

  // (a AND b) AND c == false
  Ciphertext ab_ct = and_(a_ct, b_ct);
  ASSERT_FALSE(ab_ct.is_ready());
  materialize(ab_ct);
  ASSERT_TRUE(ab_ct.is_ready());

  Ciphertext abc_ct = and_(ab_ct, c_ct);

  EXPECT_EQ(Dial<4>(decrypt(abc_ct)).index(), zero.index());
}
