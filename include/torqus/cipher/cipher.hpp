// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_CIPHER_CIPHER_HPP
#define TORQUS_CIPHER_CIPHER_HPP

#include <utility>

#include "torqus/operation/leveled/key_switch.hpp"
#include "torqus/params.hpp"
#include "torqus/structure/ciphertext/tlwe.hpp"
#include "torqus/structure/key/eval_key.hpp"

namespace torqus {

// Cipher<Lwe> is the ciphertext a user handles: Lwe-shaped, what an
// Encryptor encrypts, what the gates take and return (see
// torqus/gate/hom_and.hpp's exec), and what a Decryptor decrypts. What it
// means is up to which Dial its decrypted value is looked at through;
// through a Dial<4> it is a boolean (ticks 0 and 1).
//
//   using Ciphertext = Cipher<Lwe>;
template <typename Lwe>
using Cipher = TLWE<typename Lwe::torus_type, Lwe::n>;

// Extracted<Lwe, Rlwe> is a bootstrap's result before the KeySwitch: a TLWE
// of dimension N under the Rlwe secret's coefficients, which a gate's
// lower-level exec_impl returns. It is its own type, so it can't be passed
// where a Cipher<Lwe> is expected even when n == N and both sides share a
// Torus; key_switch below turns it into one.
template <typename Lwe, typename Rlwe>
class Extracted {
 public:
  using tlwe_type = TLWE<typename Rlwe::torus_type, Rlwe::N>;

  Extracted() = default;
  explicit Extracted(tlwe_type ct) : ct_(std::move(ct)) {}

  // The raw TLWE, for the TLWE-level operations (e.g. decrypting it under
  // the Rlwe secret with a Decryptor over that secret).
  const tlwe_type& tlwe() const& noexcept { return ct_; }
  tlwe_type&& tlwe() && noexcept { return std::move(ct_); }

 private:
  tlwe_type ct_;
};

// Switches an Extracted back to the Lwe-shaped Cipher<Lwe> with evk's
// key-switching key.
template <typename Lwe, typename Rlwe, typename Decomp, typename Kst,
          typename Key>
Cipher<Lwe> key_switch(const Extracted<Lwe, Rlwe>& extracted,
                       const EvalKey<Lwe, Rlwe, Decomp, Kst, Key>& evk) {
  return torqus::leveled::KeySwitch<ExtractedLwe<Rlwe>, Lwe, Kst>::exec_impl(
      extracted.tlwe(), evk.key_switch_key());
}

}  // namespace torqus

#endif  // TORQUS_CIPHER_CIPHER_HPP
