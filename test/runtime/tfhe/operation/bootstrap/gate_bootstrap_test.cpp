#include "tfhe/operation/bootstrap/gate_bootstrap.hpp"
#include <gtest/gtest.h>

#include <cmath>

#include "algebra/poly.hpp"
#include "algebra/utility/randomize.hpp"
#include "algebra/utility/utility.hpp"
#include "algebra/vector.hpp"

#include "tfhe/decryptor.hpp"
#include "tfhe/encryptor.hpp"
#include "tfhe/feature.hpp"
#include "tfhe/key_generation.hpp"
#include "tfhe/operation/tracked.hpp"
#include "tfhe/secret_key.hpp"
#include "tfhe/structure/ciphertext/tlwe.hpp"
#include "tfhe/structure/ciphertext/trlwe.hpp"
#include "tfhe/utility/random_generator.hpp"
#include "tfhe/utility/testvector.hpp"

#include "support/params.hpp"

namespace gate_bootstrap_test {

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

// Toy context -- same ToyParams already proven to exercise GateBootstrap
// correctly via BinaryExpansion's own Hom* gates
// (circuit/binary_expansion_test.cpp's Context1). Exists so a sanitizer
// build can run GateBootstrap's full pipeline (BlindRotate + KeySwitch +
// SampleExtract) quickly -- see CMakePresets.json's *-sanitize presets.
// Correctness still gets checked the same way as Context below; it's just
// not what the sanitizer job is there for.
using ToyContext =
    ParameterSet<ToyParams::Lwe, ToyParams::Rlwe, ToyParams::Decomp>;

// The README's parameter set (ProductionParams). NoisePolicy's own bound
// blows past 0.25 at this alpha (not asserted on, see tracked.hpp), which
// is why the real check here is VerifyCorrectness's variance-model
// threshold below, not the worst-case one.
using Context = ParameterSet<ProductionParams::Lwe, ProductionParams::Rlwe,
                             ProductionParams::Decomp>;

// A 32-bit Torus Lwe bootstrapped to a 64-bit Torus Rlwe (issue #83): in a
// TORQUS_TORUS_BITS=32 build the Rlwe side is the only one held in 64-bit
// words.
using MixedWidthContext = ParameterSet<
    lwe_params<tlwe_core_params<ModTorus<32>, 64>, noise_params<20>>,
    rlwe_params<trlwe_core_params<ModTorus<64, uint64_t>, 256>,
                noise_params<48>>,
    dcp_params<4096, 3>>;

using TestContexts =
    ::testing::Types<TestConfig<ToyContext>, TestConfig<Context, false>,
                     TestConfig<MixedWidthContext, false>>;

}  // namespace gate_bootstrap_test

template <typename Context>
class GateBootstrapFixture : public ::testing::Test {
 protected:
  using Lwe = Context::lwe_params;
  using Rlwe = Context::rlwe_params;
  using Decomp = Context::dcp_params;

  static constexpr uint32_t n = Lwe::n;

  using Torus = typename Lwe::torus_type;
  using rTorus = typename Rlwe::torus_type;
  static constexpr uint32_t N = Rlwe::N;
  static constexpr uint32_t M = 2 * N;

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
class GateBootstrapCorrectnessTest
    : public GateBootstrapFixture<typename Config::context> {
 protected:
  using Base = GateBootstrapFixture<typename Config::context>;

  using Torus = typename Base::Torus;
  using rTorus = typename Base::rTorus;

  struct TestCase {
    rTorus mu = rTorus(1u, 4u);  // Choose 1/4 in Torus as output
    Torus phase;
  };

  [[nodiscard]] std::vector<TestCase> cases() {
    return {{.phase = Torus(0u)}, {.phase = Torus(1u, 2u)}};
  }
};

TYPED_TEST_SUITE(GateBootstrapCorrectnessTest,
                 gate_bootstrap_test::TestContexts);

TYPED_TEST(GateBootstrapCorrectnessTest, VerifyCorrectness) {
  using Lwe = typename TypeParam::context::lwe_params;
  using Rlwe = typename TypeParam::context::rlwe_params;
  using Decomp = typename TypeParam::context::dcp_params;

  using Torus = Lwe::torus_type;
  constexpr uint32_t n = Lwe::n;

  using rTorus = Rlwe::torus_type;
  constexpr uint32_t N = Rlwe::N;
  constexpr uint32_t M = 2 * N;

  // Alongside the worst-case NoisePolicy check below, also check norm
  // against VarianceNoisePolicy's predicted stddev (get_variance_tracker_if(),
  // populated automatically by Encryptor/Tracked under Tracking) at a
  // single-shot 99% two-sided confidence threshold -- cheaper than a
  // many-trial statistical suite, at the cost of less power. res_ct's error
  // is a single scalar (sample-extracted LWE, not a polynomial), so
  // confidence_threshold(res_ct, 1) here (see tracker_if.hpp).

  for (const auto& tc : TestFixture::cases()) {
    // ==================================
    // Arrange
    // ==================================
    rTorus mu = tc.mu;
    Torus phase = tc.phase;

    // Prepare TLWE (constains phase)
    TLWE<Torus, n> tlwe_rot = this->lwe_encryptor_.encrypt(Torus(0u));
    tlwe_rot.b() = static_cast<Torus>(tlwe_rot.b()) + phase;

    // Prepare TestVector
    TRLWE<rTorus, N> tv;
    tv.b() = testvector::generate<rTorus, N>(rTorus(mu.value() >> 1u));

    // ==================================
    // Act
    // ==================================
    TLWE<rTorus, N> res_ct = tfhe::operation::Tracked<
        tfhe::bootstrap::GateBootstrap<Lwe, Rlwe, Decomp>,
        Tracking>::exec(mu, tv, tlwe_rot, this->BK_);

    // ==================================
    // Assert
    // ==================================
    // compute reference result
    ModInt<M> p = mod_switch<M>(phase);
    Poly<rTorus, N> rot = rotate(tv.b(), static_cast<uint32_t>((-p).value()));
    rTorus ref = static_cast<rTorus>(rot[0]) + rTorus(mu.value() / 2);

    // compute actual result
    rTorus res = this->rlwe_decryptor_.decrypt(res_ct);

    rTorus err = ref - res;
    double norm = infinity_norm(err);

    double predicted_stddev = std::sqrt(get_variance_tracker_if()->get(res_ct));
    // Pass/fail below is judged against the sub-Gaussian threshold (a
    // proven bound under Assumption 3.11); the Gaussian estimate is printed
    // only for comparison -- it assumes the error sum is exactly Gaussian,
    // an unproven modeling simplification (see the README's Bootstrap Noise
    // Bounds section).
    double variance_threshold =
        get_variance_tracker_if()->confidence_threshold(res_ct, 1);
    // lambda=log2(100): same 99% two-sided level confidence_threshold above
    // uses internally, so the two printed thresholds stay comparable.
    double lambda_99_percent = std::log2(100.0);
    double gaussian_threshold_estimate =
        gaussian_amplitude_for_max_of(1, lambda_99_percent, predicted_stddev);

    std::cout << "\n========================================\n";
    std::cout << "           Gate Bootstrap Test\n";
    std::cout << "========================================\n";

    if (TypeParam::verbose) {
      std::cout << std::left;
      std::cout << std::setw(14) << "tv" << ": " << tv << '\n';
    }

    std::cout << std::left;
    std::cout << std::setw(14) << "mu" << ": " << mu << " (" << double(mu)
              << ")\n";
    std::cout << std::setw(14) << "phase" << ": " << phase << '\n';
    std::cout << std::setw(14) << "phase(mod)" << ": " << p << '\n';
    std::cout << std::setw(14) << "expected" << ": " << ref << " ("
              << double(ref) << ")\n";
    std::cout << std::setw(14) << "actual" << ": " << res << " (" << double(res)
              << ")\n";
    std::cout << std::setw(14) << "norm         " << ": " << norm << '\n';
    std::cout << std::setw(14) << "errror_bound " << ": "
              << get_noise_tracker_if()->get(res_ct) << '\n';
    std::cout << std::setw(14) << "predicted stddev" << ": " << predicted_stddev
              << '\n';
    std::cout << std::setw(24) << "99% threshold (subG)" << ": "
              << variance_threshold << '\n';
    std::cout << std::setw(24) << "99% threshold (Gauss est.)" << ": "
              << gaussian_threshold_estimate << '\n';

    std::cout << "========================================\n\n";

    EXPECT_LE(norm, get_noise_tracker_if()->get(res_ct));
    EXPECT_LE(norm, variance_threshold);
  }
}
