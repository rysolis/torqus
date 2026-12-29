#include <gtest/gtest.h>

#include <bit>
#include <cstdint>
#include <random>

#include "torqus/algebra/poly.hpp"

#include "torqus/cryptor/detail/trgsw_cryptor.hpp"
#include "torqus/decryptor.hpp"
#include "torqus/encryptor.hpp"
#include "torqus/key_generation.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/structure/ciphertext/trgsw.hpp"
#include "torqus/structure/ciphertext/trlwe.hpp"
#include "torqus/utility/random_generator.hpp"

using namespace torqus;

namespace trgsw_encrypt_test {

// Without noise_params, encryption adds no noise, so each row's phase is
// exactly what the gadget adds to it.
template <typename Rlwe, typename Decomp>
struct ParameterSet {
  using rlwe_params = Rlwe;
  using dcp_params = Decomp;
};

using Context1 = ParameterSet<rlwe_params<trlwe_core_params<ModTorus<16>, 4>>,
                              dcp_params<4, 3>>;
// Bbit * l == qbit == the width of ModTorus<32>'s word.
using Context2 = ParameterSet<rlwe_params<trlwe_core_params<ModTorus<32>, 8>>,
                              dcp_params<256, 4>>;
// Bbit * l == qbit == the width of ModTorus<64>'s word.
using Context3 = ParameterSet<rlwe_params<trlwe_core_params<ModTorus<64>, 4>>,
                              dcp_params<65536, 4>>;

using TestContexts = ::testing::Types<Context1, Context2, Context3>;

}  // namespace trgsw_encrypt_test

template <typename Context>
class TrgswEncryptionTest : public ::testing::Test {
 protected:
  using Rlwe = typename Context::rlwe_params;
  using Decomp = typename Context::dcp_params;
  using Params = ParamsPack<Rlwe, Decomp>;

  using Torus = typename Rlwe::torus_type;
  using TorusWord = typename Torus::raw_value_type;
  using Coeff = uint_for_t<Torus>;
  static constexpr uint32_t N = Rlwe::N;
  static constexpr uint32_t l = Decomp::l;
  static constexpr uint32_t Bbit = std::bit_width(Decomp::B - 1);

  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  RandomGenerator<std::mt19937> eng_{0};

  SecretKey<Params> key_{eng_};

  // Row j's phase is -m * s and row l + j's is m, with m = mu / B^(j + 1):
  // the TRGSW of mu adds m to a()[0] of row j and to b()[0] of row l + j.
  void expect_rows(const TRGSW<Torus, N, l>& ct, uint32_t mu) {
    const Decryptor<Params> decryptor(key_);
    for (uint32_t j = 0; j < l; ++j) {
      const Torus m =
          Coeff(mu) * Torus(TorusWord{1} << (Torus::qbit - Bbit * (j + 1)));

      Poly<Torus, N> lo_ref;
      for (uint32_t i = 0; i < N; ++i) {
        lo_ref[i] = Torus{} - Coeff(key_.secret()[i]) * m;
      }
      Poly<Torus, N> hi_ref;
      hi_ref[0] = m;

      EXPECT_EQ(decryptor.decrypt(ct[j]), lo_ref) << "row " << j;
      EXPECT_EQ(decryptor.decrypt(ct[l + j]), hi_ref) << "row " << l + j;
    }
  }
};

TYPED_TEST_SUITE(TrgswEncryptionTest, trgsw_encrypt_test::TestContexts);

TYPED_TEST(TrgswEncryptionTest, RowsHoldGadgetScaledMessage) {
  using Params = typename TestFixture::Params;
  constexpr uint32_t N = TestFixture::N;

  for (const uint32_t mu : {1U, 3U}) {
    Poly<typename TestFixture::Coeff, N> pt;
    pt[0] = typename TestFixture::Coeff(mu);
    Encryptor<SecretKey<Params>, RandomGenerator<std::mt19937>> encryptor(
        this->key_, this->eng_);

    this->expect_rows(encryptor.encrypt(pt), mu);
  }
}

TYPED_TEST(TrgswEncryptionTest, PublicRowsHoldGadgetScaledMessage) {
  using Params = typename TestFixture::Params;
  constexpr uint32_t N = TestFixture::N;
  constexpr uint32_t kPkSamples = 4;

  const auto pk =
      generate_public_key<Poly<typename TestFixture::Coeff, N>, kPkSamples>(
          this->key_, this->eng_);
  for (const uint32_t mu : {1U, 3U}) {
    Poly<typename TestFixture::Coeff, N> pt;
    pt[0] = typename TestFixture::Coeff(mu);

    this->expect_rows(
        trgsw::public_encrypt<Params, kPkSamples>(pk, this->eng_, pt), mu);
  }
}

// The bootstrap key is TRGSWs of the LWE secret's bits, each made by adding
// the gadget-scaled bit to TRGSWs of 0.
TYPED_TEST(TrgswEncryptionTest, BootstrapKeyRowsHoldGadgetScaledSecret) {
  using Lwe = lwe_params<tlwe_core_params<void, 16>>;
  using Rlwe = typename TestFixture::Rlwe;
  using Decomp = typename TestFixture::Decomp;

  const SecretKey<Lwe> lwe_key(this->eng_);
  const auto bk = generate_bootstrap_key<Lwe, Rlwe, Decomp>(lwe_key, this->key_,
                                                            this->eng_);
  for (uint32_t i = 0; i < Lwe::n; ++i) {
    this->expect_rows(bk[i], static_cast<uint32_t>(lwe_key.secret()[i]));
  }
}
