#include <gtest/gtest.h>

#include <optional>
#include <random>

#include "torqus/algebra/utility/randomize.hpp"
#include "torqus/algebra/utility/utility.hpp"

#include "torqus/decryptor.hpp"
#include "torqus/encryptor.hpp"
#include "torqus/key_generation.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"

#include "support/params.hpp"
#include "support/tracking.hpp"

using namespace torqus;

namespace trlwe_encrypt_test {

template <typename Context, bool Verbose = true>
struct TestConfig {
  using context = Context;
  static constexpr bool verbose = Verbose;
};

template <typename Rlwe>
struct ParameterSet {
  using rlwe_params = Rlwe;
};

using Context1 =
    ParameterSet<rlwe_params<trlwe_core_params<ModTorus<16>, 4>, zero_noise>>;
using Context2 = ParameterSet<
    rlwe_params<trlwe_core_params<ModTorus<32>, 1024>, noise_params<25>>>;

using TestContexts =
    ::testing::Types<TestConfig<Context1>, TestConfig<Context2, false>>;

}  // namespace trlwe_encrypt_test

template <typename Context>
class TrlweEncryptionFixture : public ::testing::Test {
 protected:
  using Rlwe = typename Context::rlwe_params;

  using Torus = typename Rlwe::torus_type;
  static constexpr uint32_t N = Rlwe::N;

  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  std::mt19937 eng_{0};

  SecretKey<Rlwe> rlwe_key_{eng_};
  TrackingEncryptor<SecretKey<Rlwe>, std::mt19937> rlwe_encryptor_{rlwe_key_,
                                                                   eng_};
  Decryptor<Rlwe> rlwe_decryptor_{rlwe_key_};

  void SetUp() override {}
};

template <typename Config>
class TrlweEncryptionTest
    : public TrlweEncryptionFixture<typename Config::context> {
 protected:
  using Base = TrlweEncryptionFixture<typename Config::context>;

  using typename Base::Torus;
  static constexpr uint32_t N = Base::N;

  struct TestCase {
    Poly<Torus, N> pt;
  };

  [[nodiscard]] std::vector<TestCase> cases() {
    return {{.pt = randomize<Poly<Torus, N>>(this->eng_)}};
  }
};

TYPED_TEST_SUITE(TrlweEncryptionTest, trlwe_encrypt_test::TestContexts);

TYPED_TEST(TrlweEncryptionTest, VerifyCorrectness) {
  using Rlwe = typename TypeParam::context::rlwe_params;

  using Torus = typename Rlwe::torus_type;
  constexpr uint32_t N = Rlwe::N;

  for (const auto& tc : TestFixture::cases()) {
    // ==================================
    // Arrange
    // ==================================
    Poly<Torus, N> pt = tc.pt;

    // ==================================
    // Act
    // ==================================
    TRLWE<Torus, N> res_ct = this->rlwe_encryptor_.encrypt(pt);

    // ==================================
    // Assert
    // ==================================
    // compute reference result
    Poly<Torus, N> ref = tc.pt;

    // compute actual result
    Poly<Torus, N> res = this->rlwe_decryptor_.decrypt(res_ct);

    Poly<Torus, N> err = ref - res;
    double norm = infinity_norm(err);

    std::cout << "\n=== TRLWE Encryption Test ===\n";
    if (TypeParam::verbose) {
      std::cout << "expected :  " << ref << "\n";
      std::cout << "decrypted:  " << res << "\n";
    }
    std::cout << "infinity_norm    : " << norm << "\n";
    std::cout << "error_bound      : " << get_noise_tracker_if()->get(res_ct)
              << "\n";
    std::cout << "===============================\n\n";

    EXPECT_LE(norm, get_noise_tracker_if()->get(res_ct));
  }
}