// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_STRUCTURE_KEY_PUBLIC_KEY_HPP
#define TORQUS_STRUCTURE_KEY_PUBLIC_KEY_HPP

#include <cstdint>
#include <vector>

namespace torqus {

// A PublicKey is PkSamples independent fresh encryptions of zero under one
// secret, generated once by whoever holds that secret (see
// generate_public_key in torqus/key_generation.hpp) -- Ciphertext is whichever
// shape those samples are (TLWE for an Lwe-side secret, TRLWE/TRGSW for an
// Rlwe-side one). Anyone holding just the PublicKey can then encrypt a message
// under that same secret without ever seeing it: sum a random subset of the
// samples (still an encryption of zero, since that's closed under
// addition for all of TLWE/TRLWE/TRGSW) and fold the message in -- see
// Encryptor in torqus/encryptor.hpp for the TLWE/TRLWE case and
// trgsw::public_encrypt (cryptor/detail/trgsw_cryptor.hpp) for TRGSW's own
// gadget-scaled fold.
template <typename Ciphertext, uint32_t PkSamples_>
class PublicKey {
 public:
  static constexpr uint32_t PkSamples = PkSamples_;

  PublicKey() = default;

  Ciphertext& operator[](size_t idx) noexcept { return samples_[idx]; }
  const Ciphertext& operator[](size_t idx) const noexcept {
    return samples_[idx];
  }

 private:
  // Ciphertext isn't a numeric primitive Vector<T,Size> is built for -- see
  // trgsw.hpp's own comment.
  std::vector<Ciphertext> samples_ = std::vector<Ciphertext>(PkSamples);
};

}  // namespace torqus

#endif  // TORQUS_STRUCTURE_KEY_PUBLIC_KEY_HPP
