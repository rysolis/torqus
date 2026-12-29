// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_PRIMITIVE_CONCEPT_INTERPRETABLE_HPP
#define TORQUS_PRIMITIVE_CONCEPT_INTERPRETABLE_HPP

#include <concepts>

namespace torqus {

template <typename From, typename To>
concept interpretable_to_concept =
    std::same_as<typename std::decay_t<To>::raw_value_type,
                 typename std::decay_t<From>::raw_value_type>;

}  // namespace torqus

#endif  // TORQUS_PRIMITIVE_CONCEPT_INTERPRETABLE_HPP