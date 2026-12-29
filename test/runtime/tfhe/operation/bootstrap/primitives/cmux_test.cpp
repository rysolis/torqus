#include "torqus/operation/bootstrap/primitives/cmux.hpp"
#include <gtest/gtest.h>

#include <cmath>
#include <memory>
#include <random>

#include "torqus/primitive/torus.hpp"
#include "torqus/primitive/uint.hpp"

#include "torqus/algebra/poly.hpp"
#include "torqus/algebra/utility/randomize.hpp"
#include "torqus/algebra/utility/utility.hpp"

#include "torqus/cryptor/detail/trgsw_cryptor.hpp"
#include "torqus/decryptor.hpp"
#include "torqus/encryptor.hpp"
#include "torqus/key_generation.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/structure/ciphertext/trgsw.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"
#include "torqus/structure/key/public_key.hpp"
#include "torqus/utility/random_generator.hpp"

#include "support/tracking.hpp"

using namespace torqus;

namespace cmux_test {

template <typename Context, bool Verbose = true>
struct TestConfig {
  using context = Context;
  static constexpr bool verbose = Verbose;
};

template <typename Rlwe, typename Decomp>
struct ParameterSet {
  using rlwe_params = Rlwe;
  using dcp_params = Decomp;
};

// noise_params add real alpha -- Context2 uses the TFHE library's alpha
// for N=1024, 2^-25.
using Context1 = ParameterSet<
    rlwe_params<trlwe_core_params<ModTorus<16>, 4>, noise_params<11>>,
    dcp_params<4, 3>>;
using Context2 = ParameterSet<
    rlwe_params<trlwe_core_params<ModTorus<32>, 1024>, noise_params<25>>,
    dcp_params<256, 2>>;

using TestContexts =
    ::testing::Types<TestConfig<Context1>, TestConfig<Context2, false>>;

}  // namespace cmux_test

template <typename Context>
class CMuxFixture : public ::testing::Test {
 protected:
  using Rlwe = typename Context::rlwe_params;
  using Decomp = typename Context::dcp_params;

  using rTorus = Rlwe::torus_type;
  static constexpr uint32_t N = Rlwe::N;

  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  RandomGenerator<std::mt19937> eng_{0};

  SecretKey<ParamsPack<Rlwe, Decomp>> rlwe_key_{eng_};
  TrackingEncryptor<SecretKey<ParamsPack<Rlwe, Decomp>>,
                    RandomGenerator<std::mt19937>>
      rlwe_encryptor_{rlwe_key_, eng_};
  Decryptor<ParamsPack<Rlwe, Decomp>> rlwe_decryptor_{rlwe_key_};

  void SetUp() override {}
};

template <typename Config>
class CMuxCorrectnessTest : public CMuxFixture<typename Config::context> {
 protected:
  using Base = CMuxFixture<typename Config::context>;

  using rTorus = typename Base::rTorus;
  static constexpr uint32_t N = Base::N;

  struct TestCase {
    UInt selector;
    Poly<rTorus, N> lhs;
    Poly<rTorus, N> rhs;
  };

  [[nodiscard]] std::vector<TestCase> cases() {
    return {{.selector = UInt(0),
             .lhs = randomize<Poly<rTorus, N>>(this->eng_),
             .rhs = randomize<Poly<rTorus, N>>(this->eng_)},
            {.selector = UInt(1),
             .lhs = randomize<Poly<rTorus, N>>(this->eng_),
             .rhs = randomize<Poly<rTorus, N>>(this->eng_)}};
  }
};

TYPED_TEST_SUITE(CMuxCorrectnessTest, cmux_test::TestContexts);

TYPED_TEST(CMuxCorrectnessTest, VerifyCorrectness) {
  using Rlwe = typename TypeParam::context::rlwe_params;
  using Decomp = typename TypeParam::context::dcp_params;

  using rTorus = typename Rlwe::torus_type;
  constexpr uint32_t N = Rlwe::N;
  constexpr uint32_t l = Decomp::l;

  for (const auto& tc : TestFixture::cases()) {
    // ==================================
    // Arrange
    // ==================================
    UInt selector = tc.selector;
    Poly<rTorus, N> lhs = tc.lhs;
    Poly<rTorus, N> rhs = tc.rhs;

    Poly<UInt, N> sl;
    sl[0] = selector;
    TRGSW<rTorus, N, l> selector_ct = this->rlwe_encryptor_.encrypt(sl);

    TRLWE<rTorus, N> lhs_ct = this->rlwe_encryptor_.encrypt(lhs);
    TRLWE<rTorus, N> rhs_ct = this->rlwe_encryptor_.encrypt(rhs);

    // ==================================
    // Act
    // ==================================
    TRLWE<rTorus, N> res_ct =
        Tracked<torqus::bootstrap::CMux<Rlwe, Decomp>, Tracking>::exec(
            selector_ct, lhs_ct, rhs_ct);

    // ==================================
    // Assert
    // ==================================
    // compute reference result
    Poly<rTorus, N> ref = [selector, &lhs, &rhs] {
      if (selector == UInt(0)) {
        return lhs;
      } else {
        return rhs;
      }
    }();

    // compute actual result
    Poly<rTorus, N> res = this->rlwe_decryptor_.decrypt(res_ct);

    Poly<rTorus, N> err = ref - res;
    double norm = infinity_norm(err);

    // 99% two-sided normal threshold on VarianceNoisePolicy's predicted
    // stddev, alongside the worst-case NoisePolicy check below --
    // res_ct's error is an N-coefficient polynomial, so
    // confidence_threshold(res_ct, N); see gate_bootstrap_test.cpp and
    // support/tracking.hpp for the full rationale.
    double variance_threshold =
        get_variance_tracker_if()->confidence_threshold(res_ct, N);

    std::cout << "\n=== CMux Test ===\n";
    if (TypeParam::verbose) {
      std::cout << std::left;
      std::cout << std::setw(14) << "selector" << ": " << selector << "\n";
      std::cout << std::setw(14) << "lhs" << ": " << lhs << "\n";
      std::cout << std::setw(14) << "rhs" << ": " << rhs << "\n";
      std::cout << std::setw(14) << "expected" << ": " << ref << "\n";
      std::cout << std::setw(14) << "actual" << ": " << res << "\n";
    }
    std::cout << std::left;
    std::cout << std::setw(14) << "infinity_norm " << ": " << norm << "\n";
    std::cout << std::setw(14) << "error_bound" << ": "
              << get_noise_tracker_if()->get(res_ct) << "\n";
    std::cout << std::setw(14) << "99% threshold" << ": " << variance_threshold
              << "\n";
    std::cout << "===================\n\n";

    EXPECT_LE(norm, get_noise_tracker_if()->get(res_ct));
    EXPECT_LE(norm, variance_threshold);
  }
}

// Same selection correctness as VerifyCorrectness above, but the selector
// TRGSW is built by trgsw::public_encrypt from a publicly-generated
// PublicKey instead of rlwe_key_'s secret -- a party holding only that
// PublicKey can still produce a selector CMux accepts, without ever
// touching rlwe_key_'s secret.
TYPED_TEST(CMuxCorrectnessTest,
           VerifyCorrectnessWithPubliclyEncryptedSelector) {
  using Rlwe = typename TypeParam::context::rlwe_params;
  using Decomp = typename TypeParam::context::dcp_params;
  using Params = ParamsPack<Rlwe, Decomp>;

  using rTorus = typename Rlwe::torus_type;
  constexpr uint32_t N = Rlwe::N;
  constexpr uint32_t l = Decomp::l;
  static constexpr uint32_t kPkSamples = 8;

  for (const auto& tc : TestFixture::cases()) {
    // ==================================
    // Arrange
    // ==================================
    UInt selector = tc.selector;
    Poly<rTorus, N> lhs = tc.lhs;
    Poly<rTorus, N> rhs = tc.rhs;

    Poly<UInt, N> sl;
    sl[0] = selector;
    PublicKey<TRGSW<rTorus, N, l>, kPkSamples> pk =
        tracking::generate_public_key<Poly<UInt, N>, kPkSamples>(
            this->rlwe_key_, this->eng_);
    TRGSW<rTorus, N, l> selector_ct =
        trgsw::public_encrypt<Params, kPkSamples>(pk, this->eng_, sl);

    TRLWE<rTorus, N> lhs_ct = this->rlwe_encryptor_.encrypt(lhs);
    TRLWE<rTorus, N> rhs_ct = this->rlwe_encryptor_.encrypt(rhs);

    // ==================================
    // Act
    // ==================================
    // No Tracking feature here (unlike VerifyCorrectness above) -- selector_ct
    // never went through SecretKey::encrypt, so it was never registered with
    // get_noise_tracker_if()/get_variance_tracker_if() in the first place,
    // and summing a random subset of PkSamples independent fresh-noise
    // public-key samples doesn't carry the same single-sample noise bound
    // those formulas assume. See the plain 0.25 decode-margin check below
    // instead (same hard ceiling cited in README's Bootstrap Noise Bounds).
    TRLWE<rTorus, N> res_ct =
        Tracked<torqus::bootstrap::CMux<Rlwe, Decomp>>::exec(selector_ct,
                                                             lhs_ct, rhs_ct);

    // ==================================
    // Assert
    // ==================================
    Poly<rTorus, N> ref = [selector, &lhs, &rhs] {
      if (selector == UInt(0)) {
        return lhs;
      } else {
        return rhs;
      }
    }();

    Poly<rTorus, N> res = this->rlwe_decryptor_.decrypt(res_ct);

    Poly<rTorus, N> err = ref - res;
    double norm = infinity_norm(err);

    std::cout << "\n=== CMux Test (publicly-encrypted selector) ===\n";
    if (TypeParam::verbose) {
      std::cout << std::left;
      std::cout << std::setw(14) << "selector" << ": " << selector << "\n";
      std::cout << std::setw(14) << "lhs" << ": " << lhs << "\n";
      std::cout << std::setw(14) << "rhs" << ": " << rhs << "\n";
      std::cout << std::setw(14) << "expected" << ": " << ref << "\n";
      std::cout << std::setw(14) << "actual" << ": " << res << "\n";
    }
    std::cout << std::left;
    std::cout << std::setw(14) << "infinity_norm " << ": " << norm << "\n";
    std::cout << "===================\n\n";

    EXPECT_LT(norm, 0.25);
  }
}