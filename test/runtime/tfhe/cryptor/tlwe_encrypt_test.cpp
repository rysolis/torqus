#include <gtest/gtest.h>

#include <optional>
#include <random>

#include "torqus/decryptor.hpp"
#include "torqus/encryptor.hpp"
#include "torqus/key_generation.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"

#include "support/params.hpp"
#include "support/tracking.hpp"

using namespace torqus;

namespace tlwe_encrypt_test {

template <typename Context, bool Verbose = true>
struct TestConfig {
  using context = Context;
  static constexpr bool verbose = Verbose;
};

template <typename Lwe>
struct ParameterSet {
  using lwe_params = Lwe;
};

using Context1 =
    ParameterSet<lwe_params<tlwe_core_params<ModTorus<16>, 4>, zero_noise>>;
using Context2 = ParameterSet<
    lwe_params<tlwe_core_params<ModTorus<32>, 630>, noise_params<15>>>;

using TestContexts =
    ::testing::Types<TestConfig<Context1>, TestConfig<Context2, false>>;

}  // namespace tlwe_encrypt_test

template <typename Context>
class TlweEncryptionFixture : public ::testing::Test {
 protected:
  using Lwe = typename Context::lwe_params;

  using Torus = typename Lwe::torus_type;
  static constexpr uint32_t n = Lwe::n;

  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  std::mt19937 eng_{0};

  SecretKey<Lwe> lwe_key_{eng_};
  TrackingEncryptor<SecretKey<Lwe>, std::mt19937> lwe_encryptor_{lwe_key_,
                                                                 eng_};
  Decryptor<Lwe> lwe_decryptor_{lwe_key_};

  void SetUp() override {}
};

template <typename Config>
class TlweEncryptionTest
    : public TlweEncryptionFixture<typename Config::context> {
 protected:
  using Base = TlweEncryptionFixture<typename Config::context>;

  using Torus = typename Base::Torus;

  struct TestCase {
    Torus pt;
  };

  [[nodiscard]] std::vector<TestCase> cases() {
    return {{.pt = Torus(10u)},
            {.pt = Torus(Torus::raw_max())},
            {.pt = random_value<Torus>(this->eng_)}};
  }
};

TYPED_TEST_SUITE(TlweEncryptionTest, tlwe_encrypt_test::TestContexts);

TYPED_TEST(TlweEncryptionTest, VerifyCorrectness) {
  using Lwe = typename TypeParam::context::lwe_params;

  using Torus = typename Lwe::torus_type;
  constexpr uint32_t n = Lwe::n;

  for (const auto& tc : TestFixture::cases()) {
    // ==================================
    // Arrange
    // ==================================
    Torus pt = tc.pt;

    // ==================================
    // Act
    // ==================================
    TLWE<Torus, n> res_ct = this->lwe_encryptor_.encrypt(pt);

    // ==================================
    // Assert
    // ==================================
    // compute reference result
    Torus ref = pt;

    // compute actual result
    Torus res = this->lwe_decryptor_.decrypt(res_ct);

    Torus err = ref - res;
    double norm = infinity_norm(err);

    std::cout << "\n=== TLWE Encryption Test ===\n";
    if (TypeParam::verbose) {
      std::cout << "expected :  " << ref << "\n";
      std::cout << "decrypted:  " << res << "\n";
    }
    std::cout << "infinity_norm: " << norm << "\n";
    std::cout << "===============================\n\n";

    EXPECT_LE(norm, get_noise_tracker_if()->get(res_ct));
  }
}