// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_CRYPTOR_HPP
#define TORQUS_CRYPTOR_HPP

#include <random>
#include <utility>

#include "torqus/primitive/concept/torus.hpp"

#include "torqus/concept/tfhe.hpp"
#include "torqus/cryptor/detail/tlwe_cryptor.hpp"
#include "torqus/cryptor/detail/trgsw_cryptor.hpp"
#include "torqus/cryptor/detail/trlwe_cryptor.hpp"

namespace torqus {

template <typename Params, typename Engine>
class Cryptor {
 public:
  using params_type = Params;
  using Torus = Params::torus_type;

  Cryptor(std::shared_ptr<const UInt::raw_value_type[]> secret, Engine& eng)
      : secret_(std::move(secret)), eng_(eng) {}

  template <typename Plaintext>
    requires(tlwe_concept<Params> && std::same_as<Plaintext, Torus>)
  auto encrypt(const Plaintext& pt) {
    return tlwe::encrypt<Params>(secret_, eng_, pt);
  }

  template <typename Plaintext>
    requires(trlwe_concept<Params> &&
             std::same_as<Plaintext, Poly<Torus, Params::N>>)
  auto encrypt(const Plaintext& pt) {
    return trlwe::encrypt<Params>(secret_, eng_, pt);
  }

  template <typename Plaintext>
    requires(trlwe_concept<Params> && decompose_concept<Params> &&
             std::same_as<Plaintext, Poly<uint_for_t<Torus>, Params::N>>)
  auto encrypt(const Plaintext& pt) {
    return trgsw::encrypt<Params>(secret_, eng_, pt);
  }

 private:
  std::shared_ptr<const UInt::raw_value_type[]> secret_;
  std::reference_wrapper<Engine> eng_;
};

}  // namespace torqus

#endif  // TORQUS_CRYPTOR_HPP