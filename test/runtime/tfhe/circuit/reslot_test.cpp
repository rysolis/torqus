#include "tfhe/circuit/reslot.hpp"
#include <gtest/gtest.h>

#include <iomanip>

#include "tfhe/cipher.hpp"
#include "tfhe/feature.hpp"
#include "tfhe/params.hpp"
#include "tfhe/runtime.hpp"
#include "tfhe/utility/random_generator.hpp"

#include "support/params.hpp"

namespace circuit_reslot_test {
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

// Real noise enabled (see gate_bootstrap_test.cpp's Context).
using Context = ParameterSet<ProductionParams::Lwe, ProductionParams::Rlwe,
                             ProductionParams::Decomp, ProductionParams::Kst>;

using TestContexts = ::testing::Types<TestConfig<Context>>;
}  // namespace circuit_reslot_test

template <typename Context>
class CircuitReslotFixture : public ::testing::Test {
 protected:
  using Lwe = Context::lwe_params;
  using Rlwe = Context::rlwe_params;
  using Decomp = Context::dcp_params;
  using Kst = Context::kst_params;

  using rTorus = typename Rlwe::torus_type;
  static constexpr uint32_t N = Rlwe::N;
  using Torus = typename Lwe::torus_type;
  static constexpr uint32_t n = Lwe::n;
  static constexpr uint32_t l = Decomp::l;
  static constexpr uint32_t t = Kst::t;

  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  RandomGenerator<std::mt19937> eng_{0};

  Runtime<Lwe, RandomGenerator<std::mt19937>, Tracking> lwe_runtime_;
  Runtime<ParamsPack<Rlwe, Decomp>, RandomGenerator<std::mt19937>, Tracking>
      rlwe_runtime_;

  BootstrapKey<rTorus, N, l, n> bk_;
  KeySwitchKey<Torus, n, t, N> ksk_;
  tfhe::circuit::Reslot<2, 4, Lwe, Rlwe, Decomp, Kst> reslot_;

  void SetUp() override {
    rlwe_runtime_ = Runtime<ParamsPack<Rlwe, Decomp>,
                            RandomGenerator<std::mt19937>, Tracking>(eng_);
    lwe_runtime_ = Runtime<Lwe, RandomGenerator<std::mt19937>, Tracking>(eng_);

    bk_ = rlwe_runtime_.template generate_bootstrap_key<Lwe, Rlwe, Decomp>(
        lwe_runtime_.secret());
    ksk_ = lwe_runtime_
               .template generate_key_switch_key<ExtractedLwe<Rlwe>, Lwe, Kst>(
                   rlwe_runtime_.secret());
    reslot_ = tfhe::circuit::Reslot<2, 4, Lwe, Rlwe, Decomp, Kst>(bk_, ksk_);
  }
};

template <typename Config>
class CircuitReslotCorrectnessTest
    : public CircuitReslotFixture<typename Config::context> {
 protected:
  struct TestCase {
    bool value;
  };

  [[nodiscard]] static std::vector<TestCase> cases() {
    return {{.value = true}, {.value = false}};
  }
};

TYPED_TEST_SUITE(CircuitReslotCorrectnessTest,
                 circuit_reslot_test::TestContexts);

// A ciphertext encrypted on a Dial<2> (ticks at 0 and 1/2) comes back moved
// onto a Dial<4> (ticks at 0 and 1/4), the dial HomAnd/HomOr/HomAndNot/HomXor
// expect.
// materialize() does the KeySwitch itself -- no separate key-switching
// object needed by the caller (see Reslot's own doc comment; exec() alone
// staying Rlwe-shaped/pending is covered by CipherTest's own Reslot* tests,
// which use the same underlying tfhe::bootstrap::Reslot).
TYPED_TEST(CircuitReslotCorrectnessTest, MovesAndMaterializesInOneCall) {
  using Lwe = typename TypeParam::context::lwe_params;
  using Rlwe = typename TypeParam::context::rlwe_params;
  using Ciphertext = Cipher<Lwe, Rlwe>;

  for (const auto& tc : TestFixture::cases()) {
    const Dial<2> value(tc.value);
    Ciphertext ct = this->lwe_runtime_.encrypt(value);

    Ciphertext resloted = this->reslot_.exec(ct);
    this->reslot_.materialize(resloted);

    bool res =
        Dial<4>(this->lwe_runtime_.decrypt(resloted.ready())).index() == 1;

    std::cout << "\n========================================\n";
    std::cout << "         Circuit::Reslot Test\n";
    std::cout << "========================================\n";

    std::cout << std::left;
    std::cout << std::setw(14) << "value" << ": " << tc.value << "\n";
    std::cout << std::setw(14) << "actual" << ": " << res << "\n";

    EXPECT_EQ(res, tc.value);
  }
}

// this->reslot_ has FuseKeySwitch=false (the default): exec() calls
// Backend's plain exec_impl and materialize() does the KeySwitch.
// fused_reslot below has FuseKeySwitch=true instead, same Backend
// (GateBootstrap) -- same bk_/ksk_, same input, confirming both agree
// bit-for-bit.
TYPED_TEST(CircuitReslotCorrectnessTest, FuseKeySwitchMatchesDefault) {
  using Lwe = typename TypeParam::context::lwe_params;
  using Rlwe = typename TypeParam::context::rlwe_params;
  using Ciphertext = Cipher<Lwe, Rlwe>;
  using Decomp = typename TypeParam::context::dcp_params;
  using Kst = typename TypeParam::context::kst_params;
  using Torus = typename Lwe::torus_type;

  tfhe::circuit::Reslot<2, 4, Lwe, Rlwe, Decomp, Kst,
                        tfhe::bootstrap::GateBootstrap, true>
      fused_reslot(this->bk_, this->ksk_);

  for (const auto& tc : TestFixture::cases()) {
    const Dial<2> value(tc.value);
    Ciphertext ct = this->lwe_runtime_.encrypt(value);

    Ciphertext expected = this->reslot_.exec(ct);
    Ciphertext actual = fused_reslot.exec(ct);

    const TLWE<Torus, Lwe::n>& expected_ready =
        this->reslot_.materialize(expected);
    const TLWE<Torus, Lwe::n>& actual_ready = fused_reslot.materialize(actual);

    EXPECT_EQ(actual_ready.b(), expected_ready.b());
    for (uint32_t j = 0; j < Lwe::n; ++j) {
      EXPECT_EQ(Torus(actual_ready.a()[j]), Torus(expected_ready.a()[j]));
    }
  }
}
