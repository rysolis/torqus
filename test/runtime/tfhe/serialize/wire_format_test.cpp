#include <gtest/gtest.h>

#include <cstddef>
#include <cstdint>
#include <initializer_list>
#include <numeric>
#include <vector>

#include "torqus/primitive/modint.hpp"
#include "torqus/primitive/torus.hpp"

#include "torqus/serialize.hpp"

using namespace torqus;

// Known-answer tests for the bytes wiki/Serialization-Format.md specifies.
// The key and ciphertext tests number each Torus element 1, 2, 3, ... in
// the order the page gives, so the expected raw bytes are those numbers as
// little-endian u32 words.

namespace {

using T32 = ModTorus<32, uint32_t>;
using T64 = ModTorus<64, uint64_t>;

std::vector<std::byte> bytes(std::initializer_list<unsigned> values) {
  std::vector<std::byte> out;
  out.reserve(values.size());
  for (const unsigned v : values) {
    out.push_back(static_cast<std::byte>(v));
  }
  return out;
}

// 1, 2, ..., count as little-endian u32 words.
std::vector<std::byte> le32_sequence(uint32_t count) {
  std::vector<std::byte> out;
  for (uint32_t v = 1; v <= count; ++v) {
    for (int i = 0; i < 4; ++i) {
      out.push_back(static_cast<std::byte>((v >> (8 * i)) & 0xffu));
    }
  }
  return out;
}

// Visits every Torus element of a value in the order the format lists them.
template <typename Torus, uint32_t n, typename F>
void visit(TLWE<Torus, n>& ct, F& f) {
  for (uint32_t i = 0; i < n; ++i) {
    f(ct.a()[i]);
  }
  f(ct.b());
}

template <typename Torus, uint32_t N, typename F>
void visit(TRLWE<Torus, N>& ct, F& f) {
  for (uint32_t i = 0; i < N; ++i) {
    f(ct.a()[i]);
  }
  for (uint32_t i = 0; i < N; ++i) {
    f(ct.b()[i]);
  }
}

template <typename Torus, uint32_t N, uint32_t l, typename F>
void visit(TRGSW<Torus, N, l>& ct, F& f) {
  for (uint32_t r = 0; r < 2 * l; ++r) {
    visit(ct[r], f);
  }
}

template <typename Torus, uint32_t N, uint32_t l, uint32_t n, typename F>
void visit(BootstrapKey<Torus, N, l, n>& bk, F& f) {
  for (uint32_t i = 0; i < n; ++i) {
    visit(bk[i], f);
  }
}

template <typename Torus, uint32_t n, uint32_t t, uint32_t m, typename F>
void visit(KeySwitchKey<Torus, n, t, m>& ksk, F& f) {
  for (uint32_t i = 0; i < m; ++i) {
    for (uint32_t j = 0; j < t; ++j) {
      visit(ksk[i][j], f);
    }
  }
}

template <typename Torus, uint32_t n, uint32_t PkSamples, typename F>
void visit(PublicKey<TLWE<Torus, n>, PkSamples>& pk, F& f) {
  for (uint32_t i = 0; i < PkSamples; ++i) {
    visit(pk[i], f);
  }
}

// A value whose Torus elements, in format order, are 1, 2, ..., count.
template <typename V>
V numbered(uint32_t& count) {
  V value;
  count = 0;
  auto number = [&count](auto&& x) { x = T32(++count); };
  visit(value, number);
  return value;
}

// value's Torus elements, in format order.
template <typename V>
std::vector<uint32_t> elements(V& value) {
  std::vector<uint32_t> out;
  auto collect = [&out](auto&& x) { out.push_back(T32(x).value()); };
  visit(value, collect);
  return out;
}

// to_bytes gives expected, and from_bytes reads expected back as the value.
template <typename V>
void expect_numbered_encoding() {
  uint32_t count = 0;
  const V value = numbered<V>(count);
  const std::vector<std::byte> expected = le32_sequence(count);
  EXPECT_EQ(serialize::to_bytes(value), expected);

  std::vector<uint32_t> want(count);
  std::iota(want.begin(), want.end(), 1u);
  V read = serialize::from_bytes<V>(expected);
  EXPECT_EQ(elements(read), want);
}

}  // namespace

// Left out, Word is uint32_t for QBit <= 32 and uint64_t above.
static_assert(serialize::serialized_size<ModTorus<32>>() == 4);
static_assert(serialize::serialized_size<ModTorus<33>>() == 8);
static_assert(serialize::serialized_size<ModTorus<64>>() == 8);

TEST(SerializeWireFormatTest, ScalarsAreLittleEndianWords) {
  EXPECT_EQ(serialize::to_bytes(T32(0x01020304u)),
            bytes({0x04, 0x03, 0x02, 0x01}));
  EXPECT_EQ(serialize::to_bytes(T64(0x0102030405060708ull)),
            bytes({0x08, 0x07, 0x06, 0x05, 0x04, 0x03, 0x02, 0x01}));
  // A ModTorus takes its Word's width, not QBit's: ModTorus<16> is 4 bytes.
  EXPECT_EQ(serialize::to_bytes(ModTorus<16>(0x0102u)),
            bytes({0x02, 0x01, 0x00, 0x00}));
  EXPECT_EQ(serialize::to_bytes(ModInt<65537>(0xff01u)),
            bytes({0x01, 0xff, 0x00, 0x00}));
  // A ModInt<P> with P above 2^32 is held in 8 bytes.
  EXPECT_EQ(serialize::to_bytes(ModInt<(1ull << 40) + 7>(0x0102030405ull)),
            bytes({0x05, 0x04, 0x03, 0x02, 0x01, 0x00, 0x00, 0x00}));

  EXPECT_EQ(serialize::from_bytes<T32>(bytes({0x04, 0x03, 0x02, 0x01})).value(),
            0x01020304u);
  EXPECT_EQ(serialize::from_bytes<T64>(
                bytes({0x08, 0x07, 0x06, 0x05, 0x04, 0x03, 0x02, 0x01}))
                .value(),
            0x0102030405060708ull);
}

// TLWE: a[0], ..., a[n-1], then b.
TEST(SerializeWireFormatTest, Tlwe) {
  TLWE<T32, 2> ct;
  ct.a()[0] = T32(1u);
  ct.a()[1] = T32(2u);
  ct.b() = T32(3u);
  const auto expected = bytes({0x01, 0, 0, 0, 0x02, 0, 0, 0, 0x03, 0, 0, 0});
  EXPECT_EQ(serialize::to_bytes(ct), expected);

  const auto read = serialize::from_bytes<TLWE<T32, 2>>(expected);
  EXPECT_EQ(read.a()[0].value(), 1u);
  EXPECT_EQ(read.a()[1].value(), 2u);
  EXPECT_EQ(read.b().value(), 3u);
}

// A 64-bit Torus is written in 8-byte words.
TEST(SerializeWireFormatTest, TlweWith64BitTorus) {
  TLWE<T64, 1> ct;
  ct.a()[0] = T64(0x0102030405060708ull);
  ct.b() = T64(0x1112131415161718ull);
  EXPECT_EQ(serialize::to_bytes(ct),
            bytes({0x08, 0x07, 0x06, 0x05, 0x04, 0x03, 0x02, 0x01, 0x18, 0x17,
                   0x16, 0x15, 0x14, 0x13, 0x12, 0x11}));
}

// TRLWE: a's coefficients, then b's.
TEST(SerializeWireFormatTest, Trlwe) {
  expect_numbered_encoding<TRLWE<T32, 2>>();
}

// TRGSW: rows 0, ..., 2l-1, each a TRLWE.
TEST(SerializeWireFormatTest, Trgsw) {
  expect_numbered_encoding<TRGSW<T32, 2, 2>>();
}

// BootstrapKey: TRGSWs 0, ..., n-1.
TEST(SerializeWireFormatTest, BootstrapKey) {
  expect_numbered_encoding<BootstrapKey<T32, 2, 1, 2>>();
}

// KeySwitchKey: [i][j], i outer over m, j inner over t.
TEST(SerializeWireFormatTest, KeySwitchKey) {
  expect_numbered_encoding<KeySwitchKey<T32, 1, 2, 3>>();
}

// PublicKey: samples 0, ..., PkSamples-1, each a TLWE.
TEST(SerializeWireFormatTest, PublicKey) {
  expect_numbered_encoding<PublicKey<TLWE<T32, 1>, 3>>();
}

// The envelope of a TLWE<ModTorus<32, uint32_t>, 630>, the example in
// wiki/Serialization-Format.md: magic, version 1, desc_len 5, the descriptor
// 32, 630, 1, 32, 4, then the raw TLWE.
TEST(SerializeWireFormatTest, EnvelopeHeader) {
  using Ct = TLWE<T32, 630>;
  Ct ct;
  ct.a()[0] = T32(1u);
  ct.b() = T32(2u);

  std::vector<std::byte> expected = bytes({
      0x54, 0x51, 0x53, 0x45, 0x01, 0x00, 0x00, 0x00, 0x05, 0x00, 0x00,
      0x00, 0x20, 0x00, 0x00, 0x00, 0x76, 0x02, 0x00, 0x00, 0x01, 0x00,
      0x00, 0x00, 0x20, 0x00, 0x00, 0x00, 0x04, 0x00, 0x00, 0x00,
  });
  const auto raw = serialize::to_bytes(ct);
  ASSERT_EQ(raw.size(), std::size_t{2524});
  expected.insert(expected.end(), raw.begin(), raw.end());

  EXPECT_EQ(serialize::to_bytes_enveloped(ct), expected);

  const auto read = serialize::from_bytes_enveloped<Ct>(expected);
  EXPECT_EQ(read.a()[0].value(), 1u);
  EXPECT_EQ(read.b().value(), 2u);
}
