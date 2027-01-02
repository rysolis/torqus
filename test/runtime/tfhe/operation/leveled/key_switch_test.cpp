#include "torqus/operation/leveled/key_switch.hpp"
#include <gtest/gtest.h>

#include <bit>
#include <random>

#include "torqus/primitive/torus.hpp"

#include "torqus/algebra/poly.hpp"

#include "torqus/decryptor.hpp"
#include "torqus/encryptor.hpp"
#include "torqus/key_generation.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"
#include "torqus/structure/gadget/gadget_repr.hpp"
#include "torqus/structure/key/key_switch_key.hpp"
#include "torqus/utility/random_generator.hpp"

#include "support/params.hpp"
#include "support/tracking.hpp"

using namespace torqus;

namespace key_switch_test {

template <typename Context, bool Verbose = true>
struct TestConfig {
  using context = Context;
  static constexpr bool verbose = Verbose;
};

template <typename SrcLwe, typename DstLwe, typename Kst>
struct ParameterSet {
  using src_lwe_params = SrcLwe;
  using dst_lwe_params = DstLwe;
  using kst_params = Kst;
};

// noise_params on the destination-side Lwe add real key-switch-key noise
// (NoisePolicy<KeySwitch> reads it off the SecretKey that generates the KSK,
// i.e. dst_lwe_key_ below) -- Context2 uses the TFHE library's alpha for
// n=630, 2^-15, even though this Dst dimension isn't 630.
using Context1 = ParameterSet<
    lwe_params<tlwe_core_params<ModTorus<16>, 8>, zero_noise>,
    lwe_params<tlwe_core_params<ModTorus<16>, 5>, noise_params<11>>,
    kst_params<8, 5>>;

using Context2 = ParameterSet<
    lwe_params<tlwe_core_params<ModTorus<32>, 1024>, zero_noise>,
    lwe_params<tlwe_core_params<ModTorus<32>, 200>, noise_params<15>>,
    kst_params<4, 12>>;

// Same Dst/Kst as Context1, SrcLwe's torus widened to 32 -- a cross-width
// KeySwitch (issue #50).
using Context3 = ParameterSet<
    lwe_params<tlwe_core_params<ModTorus<32>, 8>, zero_noise>,
    lwe_params<tlwe_core_params<ModTorus<16>, 5>, noise_params<11>>,
    kst_params<8, 5>>;

using TestContexts =
    ::testing::Types<TestConfig<Context1>, TestConfig<Context2, false>,
                     TestConfig<Context3>>;

}  // namespace key_switch_test

template <typename Context>
class KeySwitchFixture : public ::testing::Test {
 public:
  using SrcLwe = Context::src_lwe_params;
  using DstLwe = Context::dst_lwe_params;
  using Kst = Context::kst_params;

  using rTorus = typename SrcLwe::torus_type;
  static constexpr uint32_t N = SrcLwe::n;

  using Torus = typename DstLwe::torus_type;
  static constexpr uint32_t n = DstLwe::n;

  static constexpr uint32_t t = Kst::t;

  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  RandomGenerator<std::mt19937> eng_{1};

  SecretKey<SrcLwe> src_lwe_key_{eng_};
  TrackingEncryptor<SecretKey<SrcLwe>, RandomGenerator<std::mt19937>>
      src_lwe_encryptor_{src_lwe_key_, eng_};

  SecretKey<DstLwe> dst_lwe_key_{eng_};
  Decryptor<DstLwe> dst_lwe_decryptor_{dst_lwe_key_};
  KeySwitchKey<Torus, n, t, N> KSK_;

  void SetUp() override {
    // Prepare Key Switch Key
    KSK_ = tracking::generate_key_switch_key<SrcLwe, DstLwe, Kst>(
        src_lwe_key_, dst_lwe_key_, eng_);
  }
};

template <typename Config>
class KeySwitchCorrectnessTest
    : public KeySwitchFixture<typename Config::context> {
 protected:
  using Base = KeySwitchFixture<typename Config::context>;
  using rTorus = typename Base::rTorus;

  struct TestCase {
    rTorus pt;
  };

  [[nodiscard]] static std::vector<TestCase> cases() {
    return {{.pt = rTorus(0u)}, {.pt = rTorus(1u)}};
  }
};

TYPED_TEST_SUITE(KeySwitchCorrectnessTest, key_switch_test::TestContexts);

TYPED_TEST(KeySwitchCorrectnessTest, VerifyCorrectness) {
  using Params = TypeParam::context;
  using SrcLwe = typename Params::src_lwe_params;
  using DstLwe = typename Params::dst_lwe_params;
  using Kst = typename Params::kst_params;

  using rTorus = typename SrcLwe::torus_type;
  constexpr uint32_t N = SrcLwe::n;

  using Torus = typename DstLwe::torus_type;
  constexpr uint32_t n = DstLwe::n;

  for (const auto& tc : TestFixture::cases()) {
    // // ==================================
    // // Arrange
    // // ==================================
    rTorus pt = tc.pt;

    // Prepare source TLWE (contains pt)
    TLWE<rTorus, N> tlwe = this->src_lwe_encryptor_.encrypt(rTorus(0u));
    tlwe.b() = static_cast<rTorus>(tlwe.b()) + pt;

    // // ==================================
    // // Act
    // // ==================================
    TLWE<Torus, n> res_ct =
        Tracked<torqus::leveled::KeySwitch<SrcLwe, DstLwe, Kst>,
                Tracking>::exec(tlwe, this->KSK_);
    // ==================================
    // Assert
    // ==================================
    // compute reference result
    Torus ref = mod_switch<Torus>(pt);

    // compute actual result
    Torus res = this->dst_lwe_decryptor_.decrypt(res_ct);

    Torus error = ref - res;
    double norm = infinity_norm(error);

    // 99% two-sided normal threshold on VarianceNoisePolicy's predicted
    // stddev, alongside the worst-case NoisePolicy check below -- res_ct's
    // error is a single scalar, so confidence_threshold(res_ct, 1); see
    // gate_bootstrap_test.cpp and support/tracking.hpp for the full
    // rationale.
    double variance_threshold =
        get_variance_tracker_if()->confidence_threshold(res_ct, 1);

    std::cout << "\n=== Key Switch Test ===\n";
    std::cout << std::setw(14) << "actual" << ": " << res << "\n";
    std::cout << std::setw(14) << "expected" << ": " << ref << "\n";
    std::cout << std::setw(14) << "error" << ": " << error << "\n";
    std::cout << std::setw(14) << "norm" << ": " << norm << "\n";
    std::cout << std::setw(14) << "error_bound " << ": "
              << get_noise_tracker_if()->get(res_ct) << '\n';
    std::cout << std::setw(14) << "99% threshold" << ": " << variance_threshold
              << '\n';
    std::cout << "=========================\n\n";

    EXPECT_LE(norm, get_noise_tracker_if()->get(res_ct));
    EXPECT_LE(norm, variance_threshold);
  }
}

// classical::gadget_digit (key_switch.hpp) round-tripped through
// classical::reconstruct (gadget_repr.hpp, same algorithm, reused here
// under Kst's own K/t) -- checks the digit math itself in isolation,
// independent of any actual LWE encryption/KSK noise.
TEST(KeySwitchGadgetDigitTest, ClassicalRoundTripRecoversValue) {
  using Kst = kst_params<8, 5>;
  using Torus = ModTorus<16>;

  Torus v(12345u);

  std::vector<Poly<UInt, 1>> repr(Kst::t);
  for (size_t i = 0; i < Kst::t; ++i) {
    repr[i] = Poly<UInt, 1>{
        torqus::leveled::key_switch_detail::classical::gadget_digit<Kst>(v, i)};
  }
  Torus res = gadget_repr_detail::classical::reconstruct<Kst::K, Kst::t, Torus>(
      repr, 0);

  constexpr uint32_t Bbit = std::bit_width(Kst::K - 1);
  double threshold = 1.0 / (1ULL << (Bbit * Kst::t));
  EXPECT_LE(infinity_norm(v - res), threshold);
}

// balanced::gadget_digit (key_switch.hpp) round-tripped by summing its
// digits back as d_i * K^-(i+1), with every digit in [-K/2, K/2) held
// modulo 2^w.
TEST(KeySwitchGadgetDigitTest, BalancedRoundTripRecoversValue) {
  using Kst = kst_params<8, 5>;
  using Torus = ModTorus<16>;
  using TorusWord = Torus::raw_value_type;
  constexpr uint32_t Bbit = std::bit_width(Kst::K - 1);

  for (uint32_t raw : {0u, 1u, 12345u, 32767u, 32768u, 65535u}) {
    Torus v(raw);

    TorusWord sum = 0;
    for (size_t i = 0; i < Kst::t; ++i) {
      auto d = static_cast<TorusWord>(
          torqus::leveled::key_switch_detail::balanced::gadget_digit<Kst>(v,
                                                                          i));
      EXPECT_LT(static_cast<TorusWord>(d + Kst::K / 2), Kst::K);
      auto scale = static_cast<TorusWord>(TorusWord{1}
                                          << (Torus::qbit - Bbit * (i + 1)));
      sum = static_cast<TorusWord>(sum + d * scale);
    }
    Torus res(sum);

    double threshold = 1.0 / (1ULL << (Bbit * Kst::t));
    EXPECT_LE(infinity_norm(v - res), threshold);
  }
}
