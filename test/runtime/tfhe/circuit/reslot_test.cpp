#include "torqus/circuit/reslot.hpp"
#include <gtest/gtest.h>

#include <iomanip>

#include "torqus/cipher.hpp"
#include "torqus/decryptor.hpp"
#include "torqus/encryptor.hpp"
#include "torqus/key_generation.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/utility/random_generator.hpp"

#include "support/params.hpp"

using namespace torqus;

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
  using Engine = RandomGenerator<std::mt19937>;

  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  Engine eng_{0};

  Keys<Lwe, Rlwe, Decomp, Kst> keys_ =
      generate_keys<Lwe, Rlwe, Decomp, Kst>(eng_);
  const SecretKey<Lwe>& secret_key_ = keys_.secret_key;
  const EvalKey<Lwe, Rlwe, Decomp, Kst>& eval_key_ = keys_.eval_key;
  Encryptor<SecretKey<Lwe>, Engine> encryptor_{secret_key_, eng_};
  Decryptor<Lwe> decryptor_{secret_key_};
  using Circuit = torqus::circuit::Reslot<2, 4, Lwe, Rlwe, Decomp, Kst>;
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
// expect, already key-switched back to Lwe-shaped.
TYPED_TEST(CircuitReslotCorrectnessTest, MovesOntoTheNewDial) {
  using Lwe = typename TypeParam::context::lwe_params;
  using Ciphertext = Cipher<Lwe>;

  for (const auto& tc : TestFixture::cases()) {
    const Dial<2> value(tc.value);
    Ciphertext ct = this->encryptor_.encrypt(value);

    Ciphertext resloted = TestFixture::Circuit::exec(ct, this->eval_key_);

    bool res = Dial<4>(this->decryptor_.decrypt(resloted)).index() == 1;

    std::cout << "\n========================================\n";
    std::cout << "         Circuit::Reslot Test\n";
    std::cout << "========================================\n";

    std::cout << std::left;
    std::cout << std::setw(14) << "value" << ": " << tc.value << "\n";
    std::cout << std::setw(14) << "actual" << ": " << res << "\n";

    EXPECT_EQ(res, tc.value);
  }
}

// Circuit has FuseKeySwitch=false (the default): exec() bootstraps
// and then key-switches. Fused below has FuseKeySwitch=true instead,
// same Backend (GateBootstrap) -- same EvalKey, same input, confirming both
// agree bit-for-bit.
TYPED_TEST(CircuitReslotCorrectnessTest, FuseKeySwitchMatchesDefault) {
  using Lwe = typename TypeParam::context::lwe_params;
  using Rlwe = typename TypeParam::context::rlwe_params;
  using Ciphertext = Cipher<Lwe>;
  using Decomp = typename TypeParam::context::dcp_params;
  using Kst = typename TypeParam::context::kst_params;
  using Torus = typename Lwe::torus_type;

  using Fused = torqus::circuit::Reslot<2, 4, Lwe, Rlwe, Decomp, Kst,
                                        torqus::bootstrap::GateBootstrap, true>;

  for (const auto& tc : TestFixture::cases()) {
    const Dial<2> value(tc.value);
    Ciphertext ct = this->encryptor_.encrypt(value);

    Ciphertext expected = TestFixture::Circuit::exec(ct, this->eval_key_);
    Ciphertext actual = Fused::exec(ct, this->eval_key_);

    EXPECT_EQ(actual.b(), expected.b());
    for (uint32_t j = 0; j < Lwe::n; ++j) {
      EXPECT_EQ(Torus(actual.a()[j]), Torus(expected.a()[j]));
    }
  }
}
