#include "torqus/utility/random_generator.hpp"
#include <gtest/gtest.h>

#include <cstdint>
#include <string>
#include <type_traits>
#include <utility>
#include <vector>

using namespace torqus;

namespace {

// The engine's first `bytes` keystream bytes, little-endian per word, as hex.
std::string keystream_hex(ChaCha20Engine& eng, size_t bytes) {
  static constexpr char digits[] = "0123456789abcdef";
  std::string hex;
  for (size_t i = 0; i < bytes / 4; ++i) {
    uint32_t word = eng();
    for (int b = 0; b < 4; ++b) {
      auto byte = static_cast<uint8_t>(word >> (8 * b));
      hex += digits[byte >> 4];
      hex += digits[byte & 0xfu];
    }
  }
  return hex;
}

std::vector<uint32_t> draw(ChaCha20Engine& eng, size_t count) {
  std::vector<uint32_t> out(count);
  for (auto& word : out) {
    word = eng();
  }
  return out;
}

}  // namespace

static_assert(!std::is_copy_constructible_v<ChaCha20Engine>);
static_assert(!std::is_copy_assignable_v<ChaCha20Engine>);
static_assert(std::is_nothrow_move_constructible_v<ChaCha20Engine>);
static_assert(std::is_same_v<SecureRandomEngine, ChaCha20Engine>);

// RFC 8439 Appendix A.1, test vectors #1 and #2: all-zero key and nonce,
// block counters 0 and 1, i.e. the first two blocks of stream 0.
TEST(ChaCha20EngineTest, MatchesRfc8439KeystreamAcrossBlocks) {
  ChaCha20Engine eng(ChaCha20Engine::key_type{});
  EXPECT_EQ(keystream_hex(eng, 64),
            "76b8e0ada0f13d90405d6ae55386bd28bdd219b8a08ded1aa836efcc8b770dc7"
            "da41597c5157488d7724e03fb8d84a376a43b8f41518a11cc387b669b2ee6586");
  EXPECT_EQ(keystream_hex(eng, 64),
            "9f07e7be5551387a98ba977c732d080dcb0f29a048e3656912c6533e32ee7aed"
            "29b721769ce64e43d57133b074d839d531ed1f28510afb45ace10a1f4b794d6f");
}

// Key bytes 00..1f, stream id in nonce words 14-15. Expected keystream from
// `openssl enc -chacha20` with IV = 8 zero counter bytes || LE64(stream).
TEST(ChaCha20EngineTest, KeyAndStreamFollowTheStateLayout) {
  ChaCha20Engine::key_type key{};
  for (uint32_t i = 0; i < 8; ++i) {
    uint32_t b = 4 * i;
    key[i] = b | ((b + 1) << 8) | ((b + 2) << 16) | ((b + 3) << 24);
  }
  ChaCha20Engine eng(key, 0x0123456789abcdefull);
  EXPECT_EQ(keystream_hex(eng, 64),
            "2ef441c1f0220993293056c89fc59053bc3b2743e435c49ce1ef9ecd8170a350"
            "44d6664395d5a01f84b82f1f0c87701186efd87cfe32136698e81567b54a6e85");
}

TEST(ChaCha20EngineTest, OsKeyedEnginesProduceDifferentStreams) {
  ChaCha20Engine a;
  ChaCha20Engine b;
  EXPECT_NE(draw(a, 16), draw(b, 16));
}

// Moving hands the stream over; the moved-from engine re-keys from the OS
// instead of repeating what the new owner produces.
TEST(ChaCha20EngineTest, MoveContinuesStreamAndRekeysSource) {
  ChaCha20Engine reference(ChaCha20Engine::key_type{});
  ChaCha20Engine source(ChaCha20Engine::key_type{});
  std::vector<uint32_t> head = draw(source, 5);
  EXPECT_EQ(head, draw(reference, 5));

  ChaCha20Engine moved(std::move(source));
  std::vector<uint32_t> expected = draw(reference, 32);
  EXPECT_EQ(draw(moved, 32), expected);

  std::vector<uint32_t> after(expected.size());
  for (auto& word : after) {
    // NOLINTNEXTLINE(bugprone-use-after-move,clang-analyzer-cplusplus.Move)
    word = source();
  }
  EXPECT_NE(after, expected);
}
