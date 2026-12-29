// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_ALGEBRA_UTILITY_RANDOMIZE_HPP
#define TORQUS_ALGEBRA_UTILITY_RANDOMIZE_HPP

#include <cmath>
#include <concepts>
#include <cstdint>
#include <random>

#include "torqus/primitive/concept/torus.hpp"
#include "torqus/primitive/modint.hpp"
#include "torqus/primitive/torus.hpp"

namespace torqus {

template <typename T>
struct default_distribution;

template <uint32_t QBit, typename Word>
struct default_distribution<ModTorus<QBit, Word>> {
  using type = std::uniform_int_distribution<Word>;
};

template <uint64_t P, typename Word>
struct default_distribution<ModInt<P, Word>> {
  using type = std::uniform_int_distribution<Word>;
};

template <typename T>
using default_distribution_t = typename default_distribution<T>::type;

template <typename T, typename Engine>
inline T random_value(Engine& eng) {
  default_distribution_t<T> dist(T::raw_min(), T::raw_max());
  return static_cast<T>(dist(eng));
}

template <typename Container, typename Engine>
inline void randomize(Container& container, Engine& eng) {
  using value_type = typename Container::value_type;
  for (size_t i = 0; i < container.size(); ++i) {
    container[i] = random_value<value_type>(eng);
  }
}

template <typename Container, typename Engine>
inline Container randomize(Engine& eng) {
  Container container;
  randomize(container, eng);
  return container;
}

// Samples a single Gaussian(0, alpha^2) error and rounds it to the nearest
// point of Torus: x - round(x) is taken into [-1/2, 1/2), scaled by 2^qbit
// and rounded as a signed integer, whose residue modulo 2^qbit is the
// result. A negative error keeps the precision of a positive one.
template <torus_concept Torus, typename Engine>
  requires requires { Torus::qbit; }
inline Torus gaussian_noise(Engine& eng, double alpha) {
  // std::normal_distribution needs a positive standard deviation.
  if (alpha == 0.0) {
    return Torus{};
  }
  std::normal_distribution<double> dist(0.0, alpha);
  const double x = dist(eng);
  double r = x - std::round(x);
  if (r >= 0.5) {
    r -= 1.0;
  }
  const double scaled =
      std::round(std::ldexp(r, static_cast<int>(Torus::qbit)));
  return Torus(static_cast<int64_t>(scaled));
}

}  // namespace torqus

#endif  // TORQUS_ALGEBRA_UTILITY_RANDOMIZE_HPP