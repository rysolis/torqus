// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_UTILITY_DETAIL_SECRET_BUFFER_HPP
#define TORQUS_UTILITY_DETAIL_SECRET_BUFFER_HPP

#include <algorithm>
#include <concepts>
#include <cstddef>
#include <cstdint>
#include <memory>
#include <random>
#include <type_traits>

// Best-effort swap protection for the secret buffer below -- see
// LockedSecretDeleter. Guard style follows
// torqus/algebra/detail/simd_lane.hpp's __ARM_NEON guard.
#if defined(__unix__) || defined(__APPLE__)
#define TORQUS_SECRET_MLOCK_ENABLED 1
#include <sys/mman.h>
#elif defined(_WIN32)
#define TORQUS_SECRET_VIRTUALLOCK_ENABLED 1
// Without NOMINMAX, <windows.h> defines min and max as macros, which break
// ChaCha20Engine::min()/max() and std::numeric_limits<T>::max().
#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#endif

#include "torqus/primitive/uint.hpp"

namespace torqus::detail {

// Zeroes count elements at p through a volatile pointer, so the writes can't
// be optimized away as dead.
template <typename T>
void wipe(T* p, std::size_t count) noexcept {
  volatile T* zeroing = p;
  for (std::size_t i = 0; i < count; ++i) {
    zeroing[i] = T{0};
  }
}

// Wipes a container holding a copy of a secret, such as a Poly of its
// coefficients, when it goes out of scope, an exception included. Declare it
// right after the container, so it runs before the container frees its
// memory.
template <typename Container>
class WipeOnExit {
 public:
  explicit WipeOnExit(Container& c) noexcept : c_(c) {}
  WipeOnExit(const WipeOnExit&) = delete;
  WipeOnExit& operator=(const WipeOnExit&) = delete;
  ~WipeOnExit() { wipe(c_.data(), c_.size()); }

 private:
  Container& c_;
};

// shared_ptr's own refcounting tells exactly when the last owner of this
// buffer (a SecretKey, its copies and keys from as() included, or an
// Encryptor or Decryptor made from one) goes away -- this deleter only needs
// to run then: wipe the bits before releasing the memory, and drop the
// best-effort swap lock taken when the buffer was allocated.
template <typename T>
struct LockedSecretDeleter {
  std::size_t count;

  void operator()(T* p) const noexcept {
    wipe(p, count);
#if defined(TORQUS_SECRET_MLOCK_ENABLED)
    munlock(p, count * sizeof(T));
#elif defined(TORQUS_SECRET_VIRTUALLOCK_ENABLED)
    VirtualUnlock(p, count * sizeof(T));
#endif
    delete[] p;
  }
};

// Locking failure (e.g. hitting RLIMIT_MEMLOCK on Linux) is deliberately
// not fatal here -- it only means this particular buffer isn't swap-proof;
// LockedSecretDeleter zeroes it on release regardless.
template <typename T>
std::shared_ptr<T[]> make_locked_secret(std::size_t count) {
  T* raw = new T[count]();
#if defined(TORQUS_SECRET_MLOCK_ENABLED)
  mlock(raw, count * sizeof(T));
#elif defined(TORQUS_SECRET_VIRTUALLOCK_ENABLED)
  VirtualLock(raw, count * sizeof(T));
#endif
  return std::shared_ptr<T[]>(raw, LockedSecretDeleter<T>{count});
}

// Tag for SecretBuffer's constructor that fills the secret from a
// caller-supplied source (e.g. a saved key) instead of an Engine.
struct secret_fill_t {
  explicit secret_fill_t() = default;
};
inline constexpr secret_fill_t secret_fill{};

// The locked, zeroed-on-release buffer behind a SecretKey: SecretSize
// coefficients, each 0 or 1. Copies share the buffer.
template <uint32_t SecretSize>
class SecretBuffer {
 public:
  using raw_value_type = UInt::raw_value_type;

  template <typename Engine>
    requires std::uniform_random_bit_generator<Engine>
  explicit SecretBuffer(Engine& eng) : secret_(random_bits(eng)) {}

  // Fills each element with next(), in order, straight into the locked
  // buffer. next() must return 0 or 1; it is not checked. If next() throws,
  // the partly filled buffer is zeroed on release like any other.
  template <typename Next>
    requires std::convertible_to<std::invoke_result_t<Next&>, raw_value_type>
  SecretBuffer(secret_fill_t /*tag*/, Next&& next)
      : secret_(
            filled([&next] { return static_cast<raw_value_type>(next()); })) {}

  // Read-only: holding the pointer keeps the secret alive.
  const std::shared_ptr<const raw_value_type[]>& shared() const noexcept {
    return secret_;
  }

 private:
  template <typename Engine>
  static std::shared_ptr<const raw_value_type[]> random_bits(Engine& eng) {
    std::uniform_int_distribution<raw_value_type> bit{0, 1};
    return filled([&] { return bit(eng); });
  }

  template <typename Generator>
  static std::shared_ptr<const raw_value_type[]> filled(Generator generate) {
    std::shared_ptr<raw_value_type[]> secret =
        make_locked_secret<raw_value_type>(SecretSize);
    std::generate(secret.get(), secret.get() + SecretSize, generate);
    return secret;
  }

  std::shared_ptr<const raw_value_type[]> secret_;
};

}  // namespace torqus::detail

#endif  // TORQUS_UTILITY_DETAIL_SECRET_BUFFER_HPP
