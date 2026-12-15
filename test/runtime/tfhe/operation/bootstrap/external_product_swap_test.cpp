#include <gtest/gtest.h>

#include <concepts>
#include <cstdint>
#include <vector>

#include "algebra/detail/negacyclic_convolution.hpp"
#include "algebra/poly.hpp"

#include "tfhe/cipher.hpp"
#include "tfhe/circuit/binary_expansion.hpp"
#include "tfhe/circuit/reslot.hpp"
#include "tfhe/feature.hpp"
#include "tfhe/gate/hom_and.hpp"
#include "tfhe/operation/bootstrap/gate_bootstrap.hpp"
#include "tfhe/operation/bootstrap/primitives/external_product.hpp"
#include "tfhe/operation/evaluator.hpp"
#include "tfhe/runtime.hpp"
#include "tfhe/structure/ciphertext/tlwe.hpp"
#include "tfhe/utility/random_generator.hpp"
#include "tfhe/utility/testvector.hpp"

#include "support/params.hpp"

// Stand-ins for the two replacement points a transform-based (e.g. NTT)
// implementation can use, each delegating its arithmetic to the default so
// the result can be compared exactly against it:
//   - CountingPolyMul replaces one polynomial multiplication, returning a
//     materialized Poly as a user-written one would.
//   - WrappedExternalProduct replaces the whole external product and works
//     on its own pre-transformed key type, played by WrappedTrgsw.
namespace external_product_swap_test {

using Lwe = ToyParams::Lwe;
using Rlwe = ToyParams::Rlwe;
using Decomp = ToyParams::Decomp;
using Kst = ToyParams::Kst;

using rTorus = Rlwe::torus_type;
constexpr uint32_t N = Rlwe::N;
constexpr uint32_t l = Decomp::l;
constexpr uint32_t n = Lwe::n;

inline int poly_mul_calls = 0;

struct CountingPolyMul {
  template <typename Torus, uint32_t Size>
  static Poly<Torus, Size> multiply(const Poly<UInt, Size>& lhs,
                                    const Poly<Torus, Size>& rhs) {
    ++poly_mul_calls;
    return negacyclic_convolution(lhs, rhs);
  }
};

template <typename R, typename D>
using CountingExternalProduct =
    tfhe::bootstrap::BasicExternalProduct<R, D, CountingPolyMul>;

template <typename L, typename R, typename D>
using CountingGateBootstrap =
    tfhe::bootstrap::BasicGateBootstrap<L, R, D, CountingExternalProduct>;

// Swapping only the multiplication keeps the standard key.
static_assert(
    std::same_as<tfhe::gate::HomAnd<Lwe, Rlwe, Decomp,
                                    CountingGateBootstrap>::bootstrap_key_type,
                 BootstrapKey<rTorus, N, l, n>>);

struct WrappedTrgsw {
  TRGSW<rTorus, N, l> trgsw;
};

template <uint32_t Size>
class WrappedBootstrapKey {
 public:
  explicit WrappedBootstrapKey(const BootstrapKey<rTorus, N, l, Size>& bk) {
    for (uint32_t i = 0; i < Size; ++i) {
      rows_[i].trgsw = bk[i];
    }
  }

  const WrappedTrgsw& operator[](size_t i) const noexcept { return rows_[i]; }

 private:
  std::vector<WrappedTrgsw> rows_ = std::vector<WrappedTrgsw>(Size);
};

inline int wrapped_calls = 0;

template <typename R, typename D>
class WrappedExternalProduct {
 public:
  template <uint32_t Size>
  using bootstrap_key_type = WrappedBootstrapKey<Size>;

  template <torus_concept Torus>
  static TRLWE<Torus, R::N> exec_impl(const WrappedTrgsw& key,
                                      const TRLWE<Torus, R::N>& trlwe) {
    ++wrapped_calls;
    return tfhe::bootstrap::ExternalProduct<R, D>::exec_impl(key.trgsw, trlwe);
  }
};

template <typename L, typename R, typename D>
using WrappedGateBootstrap =
    tfhe::bootstrap::BasicGateBootstrap<L, R, D, WrappedExternalProduct>;

// The default Backend still takes the standard key.
static_assert(
    std::same_as<
        tfhe::bootstrap::GateBootstrap<Lwe, Rlwe, Decomp>::bootstrap_key_type,
        BootstrapKey<rTorus, N, l, n>>);

// Gates and circuits take the key type of the Backend they are given.
static_assert(
    std::same_as<tfhe::gate::HomAnd<Lwe, Rlwe, Decomp,
                                    WrappedGateBootstrap>::bootstrap_key_type,
                 WrappedBootstrapKey<n>>);
static_assert(std::same_as<tfhe::circuit::BinaryExpansion<
                               4, Lwe, Rlwe, Decomp, Kst,
                               WrappedGateBootstrap>::bootstrap_key_type,
                           WrappedBootstrapKey<n>>);
static_assert(std::same_as<
              tfhe::circuit::Reslot<2, 4, Lwe, Rlwe, Decomp, Kst,
                                    WrappedGateBootstrap>::bootstrap_key_type,
              WrappedBootstrapKey<n>>);

}  // namespace external_product_swap_test

using namespace external_product_swap_test;

class ExternalProductSwapTest : public ::testing::Test {
 protected:
  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  RandomGenerator<std::mt19937> eng_{0};

  Runtime<Lwe, RandomGenerator<std::mt19937>> lwe_runtime_{eng_};
  Runtime<ParamsPack<Rlwe, Decomp>, RandomGenerator<std::mt19937>>
      rlwe_runtime_{eng_};

  BootstrapKey<rTorus, N, l, n> bk_ =
      rlwe_runtime_.template generate_bootstrap_key<Lwe, Rlwe, Decomp>(
          lwe_runtime_.secret());
};

TEST_F(ExternalProductSwapTest, HomAndUsesSwappedExternalProductAndKey) {
  const WrappedBootstrapKey<n> wrapped_bk(bk_);
  Boundary<Lwe, Rlwe, Decomp, RandomGenerator<std::mt19937>> boundary(
      lwe_runtime_, rlwe_runtime_);

  for (bool lhs : {false, true}) {
    for (bool rhs : {false, true}) {
      Cipher<Lwe, Rlwe> lhs_ct = boundary.template lift<4>(lhs);
      Cipher<Lwe, Rlwe> rhs_ct = boundary.template lift<4>(rhs);

      wrapped_calls = 0;
      const auto swapped =
          tfhe::gate::HomAnd<Lwe, Rlwe, Decomp,
                             WrappedGateBootstrap>::exec_impl(lhs_ct.ready(),
                                                              rhs_ct.ready(),
                                                              wrapped_bk);
      // One external product per CMux, one CMux per BlindRotate round.
      EXPECT_EQ(static_cast<int>(n), wrapped_calls);

      const auto reference = tfhe::gate::HomAnd<Lwe, Rlwe, Decomp>::exec_impl(
          lhs_ct.ready(), rhs_ct.ready(), bk_);
      for (uint32_t i = 0; i < N; ++i) {
        EXPECT_EQ(reference.a()[i], swapped.a()[i]);
      }
      EXPECT_EQ(reference.b(), swapped.b());

      Cipher<Lwe, Rlwe> res_ct(swapped);
      EXPECT_EQ(lhs && rhs, boundary.template drop<4>(res_ct));
    }
  }
}

TEST_F(ExternalProductSwapTest, HomAndUsesSwappedPolyMul) {
  Boundary<Lwe, Rlwe, Decomp, RandomGenerator<std::mt19937>> boundary(
      lwe_runtime_, rlwe_runtime_);

  for (bool lhs : {false, true}) {
    for (bool rhs : {false, true}) {
      Cipher<Lwe, Rlwe> lhs_ct = boundary.template lift<4>(lhs);
      Cipher<Lwe, Rlwe> rhs_ct = boundary.template lift<4>(rhs);

      poly_mul_calls = 0;
      const auto swapped =
          tfhe::gate::HomAnd<Lwe, Rlwe, Decomp,
                             CountingGateBootstrap>::exec_impl(lhs_ct.ready(),
                                                               rhs_ct.ready(),
                                                               bk_);
      // 4l multiplications per external product, one per BlindRotate round.
      EXPECT_EQ(static_cast<int>(4 * l * n), poly_mul_calls);

      const auto reference = tfhe::gate::HomAnd<Lwe, Rlwe, Decomp>::exec_impl(
          lhs_ct.ready(), rhs_ct.ready(), bk_);
      for (uint32_t i = 0; i < N; ++i) {
        EXPECT_EQ(reference.a()[i], swapped.a()[i]);
      }
      EXPECT_EQ(reference.b(), swapped.b());

      Cipher<Lwe, Rlwe> res_ct(swapped);
      EXPECT_EQ(lhs && rhs, boundary.template drop<4>(res_ct));
    }
  }
}

// Swapping only the multiplication keeps the standard key, so the bootstrap
// noise analysis still applies and gives the same bound as the default.
TEST(ExternalProductSwapTrackingTest, SwappedPolyMulIsTracked) {
  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  RandomGenerator<std::mt19937> eng{0};
  Runtime<Lwe, RandomGenerator<std::mt19937>, Tracking> lwe_runtime(eng);
  Runtime<ParamsPack<Rlwe, Decomp>, RandomGenerator<std::mt19937>, Tracking>
      rlwe_runtime(eng);
  const auto bk =
      rlwe_runtime.template generate_bootstrap_key<Lwe, Rlwe, Decomp>(
          lwe_runtime.secret());

  const rTorus mu(1u, 4u);
  TRLWE<rTorus, N> tv;
  tv.b() = testvector::generate<rTorus, N>(rTorus(mu.value() >> 1u));
  const TLWE<Lwe::torus_type, n> tlwe =
      lwe_runtime.encrypt(Lwe::torus_type(0u));

  const auto swapped =
      tfhe::operation::Evaluator<CountingGateBootstrap<Lwe, Rlwe, Decomp>,
                                 Tracking>::exec(mu, tv, tlwe, bk);
  const auto reference = tfhe::operation::Evaluator<
      tfhe::bootstrap::GateBootstrap<Lwe, Rlwe, Decomp>, Tracking>::exec(mu, tv,
                                                                         tlwe,
                                                                         bk);

  EXPECT_EQ(get_noise_tracker_if()->get(reference),
            get_noise_tracker_if()->get(swapped));
  EXPECT_EQ(get_variance_tracker_if()->get(reference),
            get_variance_tracker_if()->get(swapped));
}
