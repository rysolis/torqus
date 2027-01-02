#include "torqus/circuit/binary_expansion.hpp"
#include <gtest/gtest.h>

#include <array>
#include <iomanip>
#include <stdexcept>
#include <vector>

#include "torqus/primitive/torus.hpp"

#include "torqus/cipher.hpp"
#include "torqus/decryptor.hpp"
#include "torqus/encryptor.hpp"
#include "torqus/key_generation.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/utility/random_generator.hpp"

#include "support/params.hpp"

using namespace torqus;

namespace binary_expansion_test {

template <typename Context, bool Verbose = true>
struct TestConfig {
  using context = Context;
  static constexpr bool verbose = Verbose;
};

template <typename Lwe, typename Rlwe, typename Decomp, typename Kst>
struct ParameterSet {
  using lwe_params = Lwe;
  using rlwe_params = Rlwe;
  using dcp_params = Decomp;
  using kst_params = Kst;
};

using Context1 = ParameterSet<ToyParams::Lwe, ToyParams::Rlwe,
                              ToyParams::Decomp, ToyParams::Kst>;

// Real noise enabled (see gate_bootstrap_test.cpp's Context). kst_params's
// base must stay small here -- KeySwitch noise grows as N*t*(K-1) (see
// noise.hpp), so K=256 blows past the decode margin; ProductionParams::Kst
// uses K=8.
using Context2 = ParameterSet<ProductionParams::Lwe, ProductionParams::Rlwe,
                              ProductionParams::Decomp, ProductionParams::Kst>;

using TestContexts =
    ::testing::Types<TestConfig<Context1>, TestConfig<Context2, false>>;
}  // namespace binary_expansion_test

template <typename Context>
class BinaryExpansionFixture : public ::testing::Test {
 protected:
  using Lwe = Context::lwe_params;
  using Rlwe = Context::rlwe_params;
  using Decomp = Context::dcp_params;
  using Kst = Context::kst_params;
  using Engine = RandomGenerator<std::mt19937>;

  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  Engine eng_{0};

  Keys<Lwe, Rlwe, Decomp, Kst> keys_ =
      generate_keys<Lwe, Rlwe, Decomp, Kst>(eng_);
  const SecretKey<Lwe>& secret_key_ = keys_.secret_key;
  const EvalKey<Lwe, Rlwe, Decomp, Kst>& eval_key_ = keys_.eval_key;
  Encryptor<SecretKey<Lwe>, Engine> encryptor_{secret_key_, eng_};
  Decryptor<Lwe> decryptor_{secret_key_};
  using Circuit = torqus::circuit::BinaryExpansion<4, Lwe, Rlwe, Decomp, Kst>;
};

template <typename Config>
class BinaryExpansionCorrectnessTest
    : public BinaryExpansionFixture<typename Config::context> {
 protected:
  // BinaryExpansion<4, ...> turns a 2-bit operand into a one-hot 4-output
  // vector -- exactly one output (at index `hot`) decodes to true, the
  // rest to false.
  struct TestCase {
    bool a;
    bool b;
    uint32_t hot;
  };

  [[nodiscard]] static std::vector<TestCase> cases() {
    return {{.a = false, .b = false, .hot = 0},
            {.a = true, .b = false, .hot = 1},
            {.a = false, .b = true, .hot = 2},
            {.a = true, .b = true, .hot = 3}};
  }
};

TYPED_TEST_SUITE(BinaryExpansionCorrectnessTest,
                 binary_expansion_test::TestContexts);

TYPED_TEST(BinaryExpansionCorrectnessTest, VerifyCorrectness) {
  using Lwe = typename TypeParam::context::lwe_params;
  using Ciphertext = Cipher<Lwe>;

  for (const auto& tc : TestFixture::cases()) {
    // ==================================
    // Arrange
    // ==================================
    const Dial<4> a(tc.a);
    const Dial<4> b(tc.b);
    std::vector<Ciphertext> operand_ct{this->encryptor_.encrypt(a),
                                       this->encryptor_.encrypt(b)};

    // ==================================
    // Act
    // ==================================
    std::array<Ciphertext, 4> res_ct =
        TestFixture::Circuit::exec(operand_ct, this->eval_key_);

    // ==================================
    // Assert
    // ==================================
    std::cout << "\n========================================\n";
    std::cout << "         BinaryExpansion Test\n";
    std::cout << "========================================\n";

    std::cout << std::left;
    std::cout << std::setw(14) << "operand" << ": (" << tc.a << ", " << tc.b
              << ")\n";
    std::cout << std::setw(14) << "hot index" << ": " << tc.hot << "\n";

    for (uint32_t i = 0; i < 4; ++i) {
      bool res = Dial<4>(this->decryptor_.decrypt(res_ct[i])).index() == 1;
      bool expected = (i == tc.hot);
      EXPECT_EQ(res, expected);
    }
  }
}

// One slot at a time via exec_slot_impl -- a caller farming slots across its
// own thread pool instead of computing all H at once.
TYPED_TEST(BinaryExpansionCorrectnessTest, OneSlotAtATime) {
  using Lwe = typename TypeParam::context::lwe_params;
  using Ciphertext = Cipher<Lwe>;

  for (const auto& tc : TestFixture::cases()) {
    const Dial<4> a(tc.a);
    const Dial<4> b(tc.b);
    std::vector<Ciphertext> operand_ct{this->encryptor_.encrypt(a),
                                       this->encryptor_.encrypt(b)};

    for (uint32_t h = 0; h < 4; ++h) {
      Ciphertext res_ct =
          TestFixture::Circuit::exec_slot_impl(h, operand_ct, this->eval_key_);
      bool res = Dial<4>(this->decryptor_.decrypt(res_ct)).index() == 1;
      bool expected = (h == tc.hot);
      EXPECT_EQ(res, expected);
    }
  }
}

// Circuit has FuseKeySwitch=false (the default): each step
// bootstraps and then key-switches. Fused below has
// FuseKeySwitch=true instead, same Backend (GateBootstrap) -- same EvalKey,
// same inputs, confirming both branches agree bit-for-bit.
TYPED_TEST(BinaryExpansionCorrectnessTest, FusedKeySwitchMatchesDefault) {
  using Lwe = typename TypeParam::context::lwe_params;
  using Rlwe = typename TypeParam::context::rlwe_params;
  using Ciphertext = Cipher<Lwe>;
  using Decomp = typename TypeParam::context::dcp_params;
  using Kst = typename TypeParam::context::kst_params;
  using Torus = typename Lwe::torus_type;

  using Fused =
      torqus::circuit::BinaryExpansion<4, Lwe, Rlwe, Decomp, Kst,
                                       torqus::bootstrap::GateBootstrap, true>;

  for (const auto& tc : TestFixture::cases()) {
    const Dial<4> a(tc.a);
    const Dial<4> b(tc.b);
    std::vector<Ciphertext> operand_ct{this->encryptor_.encrypt(a),
                                       this->encryptor_.encrypt(b)};

    std::array<Ciphertext, 4> expected =
        TestFixture::Circuit::exec(operand_ct, this->eval_key_);
    std::array<Ciphertext, 4> actual = Fused::exec(operand_ct, this->eval_key_);

    for (uint32_t h = 0; h < 4; ++h) {
      EXPECT_EQ(actual[h].b(), expected[h].b());
      for (uint32_t j = 0; j < Lwe::n; ++j) {
        EXPECT_EQ(Torus(actual[h].a()[j]), Torus(expected[h].a()[j]));
      }
    }
  }
}

using BinaryExpansionToyTest =
    BinaryExpansionFixture<binary_expansion_test::Context1>;

// BinaryExpansion<4, ...> takes exactly two bits: one too few or too many is
// rejected, not read past or ignored.
TEST_F(BinaryExpansionToyTest, RejectsAWrongNumberOfBits) {
  using Ciphertext = Cipher<ToyParams::Lwe>;
  const Ciphertext bit = encryptor_.encrypt(Dial<4>(true));

  for (const std::vector<Ciphertext>& bits :
       {std::vector<Ciphertext>{}, std::vector<Ciphertext>{bit},
        std::vector<Ciphertext>{bit, bit, bit}}) {
    EXPECT_THROW(Circuit::exec(bits, eval_key_), std::invalid_argument)
        << bits.size() << " bits";
    EXPECT_THROW(Circuit::exec_slot_impl(0, bits, eval_key_),
                 std::invalid_argument)
        << bits.size() << " bits";
  }
}
