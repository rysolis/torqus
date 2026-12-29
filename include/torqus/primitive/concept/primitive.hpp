// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_PRIMITIVE_CONCEPT_PRIMITIVE_HPP
#define TORQUS_PRIMITIVE_CONCEPT_PRIMITIVE_HPP

#include <concepts>
#include <type_traits>
#include <utility>

namespace torqus {

// Primitive types exposed by the library.
template <typename T>
concept primitive_concept =
    std::is_trivially_copyable_v<T> && std::is_standard_layout_v<T> &&
    std::has_unique_object_representations_v<T>;

}  // namespace torqus

#endif  // TORQUS_PRIMITIVE_CONCEPT_PRIMITIVE_HPP