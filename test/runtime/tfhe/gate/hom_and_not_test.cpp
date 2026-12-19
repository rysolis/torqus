#include <gtest/gtest.h>

#include "tfhe/cipher.hpp"
#include "tfhe/decryptor.hpp"
#include "tfhe/encryptor.hpp"
#include "tfhe/feature.hpp"
#include "tfhe/gate/hom_and_not.hpp"
#include "tfhe/key_generation.hpp"
#include "tfhe/operation/evaluator.hpp"
#include "tfhe/operation/leveled/add.hpp"
#include "tfhe/operation/leveled/sub.hpp"
#include "tfhe/params.hpp"
#include "tfhe/secret_key.hpp"
#include "tfhe/structure/ciphertext/tlwe.hpp"
#include "tfhe/utility/random_generator.hpp"

#include "support/params.hpp"

namespace hom_and_not_test {
template <typename Context, bool Verbose = true>
struct TestConfig {
  using context = Context;
  static constexpr bool verbose = Verbose;
};

template <typename Lwe, typename Rlwe, typename Decomp>
struct ParameterSet {
  using lwe_params = Lwe;
  using rlwe_params = Rlwe;
  using dcp_params = Decomp;
};

// Real noise enabled (see gate_bootstrap_test.cpp's Context).
using Context = ParameterSet<ProductionParams::Lwe, ProductionParams::Rlwe,
                             ProductionParams::Decomp>;

using TestContexts = ::testing::Types<TestConfig<Context>>;
}  // namespace hom_and_not_test

template <typename Context>
class HomAndNotFixture : public ::testing::Test {
 protected:
  using Lwe = Context::lwe_params;
  using Rlwe = Context::rlwe_params;
  using Decomp = Context::dcp_params;

  static constexpr uint32_t n = Lwe::n;

  using Torus = typename Lwe::torus_type;
  using rTorus = typename Rlwe::torus_type;
  static constexpr uint32_t N = Rlwe::N;

  static constexpr uint32_t l = Decomp::l;

  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  RandomGenerator<std::mt19937> eng_{0};

  SecretKey<Lwe> lwe_key_{eng_};
  Encryptor<SecretKey<Lwe>, RandomGenerator<std::mt19937>, Tracking>
      lwe_encryptor_{lwe_key_, eng_};
  SecretKey<ParamsPack<Rlwe, Decomp>> rlwe_key_{eng_};
  Decryptor<ParamsPack<Rlwe, Decomp>> rlwe_decryptor_{rlwe_key_};

  BootstrapKey<rTorus, N, l, n> BK_;

  void SetUp() override {
    // Prepare Bootstrapkey
    BK_ = generate_bootstrap_key<Lwe, Rlwe, Decomp, Tracking>(lwe_key_,
                                                              rlwe_key_, eng_);
  }
};

template <typename Config>
class HomAndNotCorrectnessTest
    : public HomAndNotFixture<typename Config::context> {
 protected:
  struct TestCase {
    bool lhs;
    bool rhs;
    bool ref;
  };

  [[nodiscard]] static std::vector<TestCase> cases() {
    return {{.lhs = true, .rhs = true, .ref = false},
            {.lhs = false, .rhs = true, .ref = false},
            {.lhs = true, .rhs = false, .ref = true},
            {.lhs = false, .rhs = false, .ref = false}};
  }
};

TYPED_TEST_SUITE(HomAndNotCorrectnessTest, hom_and_not_test::TestContexts);

TYPED_TEST(HomAndNotCorrectnessTest, VerifyCorrectness) {
  using Lwe = typename TypeParam::context::lwe_params;
  using Rlwe = typename TypeParam::context::rlwe_params;
  using Ciphertext = Cipher<Lwe>;
  using Decomp = typename TypeParam::context::dcp_params;

  for (const auto& tc : TestFixture::cases()) {
    // ==================================
    // Arrange
    // ==================================
    const Dial<4> lhs(tc.lhs);
    const Dial<4> rhs(tc.rhs);
    Ciphertext lhs_ct = this->lwe_encryptor_.encrypt(lhs);
    Ciphertext rhs_ct = this->lwe_encryptor_.encrypt(rhs);

    // ==================================
    // Act
    // ==================================
    const auto res_ct = tfhe::gate::HomAndNot<Lwe, Rlwe, Decomp>::exec_impl(
        lhs_ct, rhs_ct, this->BK_);

    // ==================================
    // Assert
    // ==================================
    bool res =
        Dial<4>(this->rlwe_decryptor_.decrypt(res_ct.tlwe())).index() == 1;

    std::cout << "\n========================================\n";
    std::cout << "           HomAndNot Test\n";
    std::cout << "========================================\n";

    std::cout << std::left;
    std::cout << std::setw(14) << "lhs" << ": " << tc.lhs << "\n";
    std::cout << std::setw(14) << "rhs" << ": " << tc.rhs << "\n";
    std::cout << std::setw(14) << "expected" << ": " << tc.ref << "\n";
    std::cout << std::setw(14) << "actual" << ": " << res << "\n";

    EXPECT_EQ(res, tc.ref);
  }
}
