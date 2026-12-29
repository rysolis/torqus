// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_PRIMITIVE_CONCEPT_TORUS_HPP
#define TORQUS_PRIMITIVE_CONCEPT_TORUS_HPP

#include <cstdint>
#include <type_traits>

namespace torqus {

template <uint32_t QBit, typename Word>
class ModTorus;

template <typename T>
inline constexpr bool is_mod_torus_v = false;

template <uint32_t QBit, typename Word>
inline constexpr bool is_mod_torus_v<ModTorus<QBit, Word>> = true;

template <typename Torus>
concept torus_concept = is_mod_torus_v<std::remove_cvref_t<Torus>>;

}  // namespace torqus

#endif  // TORQUS_PRIMITIVE_CONCEPT_TORUS_HPP
