#include <gtest/gtest.h>

#include <algorithm>
#include <array>
#include <concepts>
#include <cstddef>
#include <cstdint>
#include <utility>
#include <vector>

#include "algebra/poly.hpp"
#include "algebra/poly_mul.hpp"

#include "tfhe/cipher.hpp"
#include "tfhe/circuit/binary_expansion.hpp"
#include "tfhe/circuit/reslot.hpp"
#include "tfhe/gate/hom_and.hpp"
#include "tfhe/operation/bootstrap/gate_bootstrap.hpp"
#include "tfhe/operation/bootstrap/primitives/external_product.hpp"
#include "tfhe/runtime.hpp"
#include "tfhe/serialize.hpp"
#include "tfhe/structure/ciphertext/tlwe.hpp"
#include "tfhe/structure/key/bootstrap_key.hpp"
#include "tfhe/utility/random_generator.hpp"

#include "support/params.hpp"

// Stand-ins for the replacement points a transform-based (e.g. NTT)
// implementation can use, each delegating its arithmetic to the default so
// the result can be compared exactly against it:
//   - CountingTransformPolyMul is a transform-based PolyMul whose transform
//     is the identity: it counts forward, multiply and inverse calls.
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

// Preparing a key for SchoolbookPolyMul gives the key itself.
static_assert(
    std::same_as<decltype(bootstrap_key::prepare<SchoolbookPolyMul>(
                     std::declval<const BootstrapKey<rTorus, N, l, n>&>())),
                 const BootstrapKey<rTorus, N, l, n>&>);

// A transformed polynomial. The transform is the identity, but the type
// differs from Poly, as a real transform's would.
template <typename T>
struct Coefficients {
  Poly<T, N> poly{};

  Coefficients& operator+=(const Coefficients& other) {
    poly += other.poly;
    return *this;
  }
};

inline int forward_calls = 0;
inline int transformed_mul_calls = 0;
inline int inverse_calls = 0;

struct CountingTransformPolyMul {
  template <typename T>
  static Coefficients<T> forward(const Poly<T, N>& poly) {
    ++forward_calls;
    return {poly};
  }

  template <typename T>
  static Coefficients<T> multiply(const Coefficients<UInt>& lhs,
                                  const Coefficients<T>& rhs) {
    ++transformed_mul_calls;
    return {Poly<T, N>(SchoolbookPolyMul::multiply(lhs.poly, rhs.poly))};
  }

  template <typename T>
  static Poly<T, N> inverse(const Coefficients<T>& acc) {
    ++inverse_calls;
    return acc.poly;
  }
};

using TransformedKey = BootstrapKey<rTorus, N, l, n, CountingTransformPolyMul>;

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

// The default Backend's own key type is the key as generated.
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

// The circuits' factories take the key's type from the key.
static_assert(std::same_as<
              decltype(tfhe::circuit::make_reslot<2, 4, Lwe, Rlwe, Decomp, Kst>(
                  std::declval<const TransformedKey&>(),
                  std::declval<
                      const KeySwitchKey<Lwe::torus_type, n, Kst::t, N>&>())),
              tfhe::circuit::Reslot<2, 4, Lwe, Rlwe, Decomp, Kst,
                                    tfhe::bootstrap::GateBootstrap, false,
                                    TransformedKey>>);

}  // namespace external_product_swap_test

// The transformed polynomial's encoding, written alongside it, as the
// author of a transform-based PolyMul would.
template <typename T>
struct serialize::Serde<external_product_swap_test::Coefficients<T>> {
  using Poly = ::Poly<T, external_product_swap_test::N>;

  static constexpr std::size_t byte_size() { return Serde<Poly>::byte_size(); }
  static constexpr auto descriptor() {
    // Any tag that keeps it apart from the plain Poly's descriptor.
    return detail::concat(std::array<uint32_t, 1>{0xC0EFu},
                          Serde<Poly>::descriptor());
  }

  static void serialize(Writer& w,
                        const external_product_swap_test::Coefficients<T>& c) {
    Serde<Poly>::serialize(w, c.poly);
  }

  static external_product_swap_test::Coefficients<T> deserialize(Reader& r) {
    return {Serde<Poly>::deserialize(r)};
  }
};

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

TEST_F(ExternalProductSwapTest, HomAndAccumulatesInTransformedDomain) {
  forward_calls = 0;
  const auto prepared_bk =
      bootstrap_key::prepare<CountingTransformPolyMul>(bk_);
  // Both polynomials of the 2l rows of each of the n TRGSWs, once.
  EXPECT_EQ(static_cast<int>(4 * l * n), forward_calls);

  Boundary<Lwe, Rlwe, Decomp, RandomGenerator<std::mt19937>> boundary(
      lwe_runtime_, rlwe_runtime_);
  Cipher<Lwe, Rlwe> lhs_ct = boundary.template lift<4>(true);
  Cipher<Lwe, Rlwe> rhs_ct = boundary.template lift<4>(true);

  forward_calls = 0;
  transformed_mul_calls = 0;
  inverse_calls = 0;
  const auto swapped = tfhe::gate::HomAnd<Lwe, Rlwe, Decomp>::exec_impl(
      lhs_ct.ready(), rhs_ct.ready(), prepared_bk);
  // Per external product (one per BlindRotate round): each of the 2l digits
  // is transformed once, 4l products are accumulated, and only the two sums
  // are transformed back.
  EXPECT_EQ(static_cast<int>(2 * l * n), forward_calls);
  EXPECT_EQ(static_cast<int>(4 * l * n), transformed_mul_calls);
  EXPECT_EQ(static_cast<int>(2 * n), inverse_calls);

  // Bit-identical to the gate run with the key as generated.
  const auto reference = tfhe::gate::HomAnd<Lwe, Rlwe, Decomp>::exec_impl(
      lhs_ct.ready(), rhs_ct.ready(), bk_);
  for (uint32_t i = 0; i < N; ++i) {
    EXPECT_EQ(reference.a()[i], swapped.a()[i]);
  }
  EXPECT_EQ(reference.b(), swapped.b());
}

// The transformed key serializes through the transformed polynomial's own
// Serde, and comes back as it was.
TEST_F(ExternalProductSwapTest, KeyRoundTrips) {
  using Key = TransformedKey;

  const Key transformed = bootstrap_key::prepare<CountingTransformPolyMul>(bk_);

  const auto bytes = serialize::to_bytes(transformed);
  EXPECT_EQ(serialize::Serde<Key>::byte_size(), bytes.size());
  const auto restored = serialize::from_bytes<Key>(bytes);

  for (uint32_t i = 0; i < n; ++i) {
    for (uint32_t j = 0; j < 2 * l; ++j) {
      EXPECT_EQ(transformed[i][j].a().poly, restored[i][j].a().poly);
      EXPECT_EQ(transformed[i][j].b().poly, restored[i][j].b().poly);
    }
  }

  // The envelope tells the transformed key from the standard one.
  EXPECT_FALSE(std::ranges::equal(
      serialize::Serde<Key>::descriptor(),
      serialize::Serde<BootstrapKey<rTorus, N, l, n>>::descriptor()));
}
