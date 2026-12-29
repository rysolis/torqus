// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_PRIMITIVE_CONCEPT_CONVERTIBLE_HPP
#define TORQUS_PRIMITIVE_CONCEPT_CONVERTIBLE_HPP

#include <concepts>
#include <utility>

namespace torqus {

template <typename From, typename To>
concept lvalue_explicitly_convertible_to_concept =
    requires(From& x) { static_cast<To>(x); };

template <typename From, typename To>
concept rvalue_explicitly_convertible_to_concept =
    requires(From&& x) { static_cast<To>(std::move(x)); };

template <typename From, typename To>
concept explicitly_convertible_to_concept =
    lvalue_explicitly_convertible_to_concept<From, To> ||
    rvalue_explicitly_convertible_to_concept<From, To>;

}  // namespace torqus

#endif  // TORQUS_PRIMITIVE_CONCEPT_CONVERTIBLE_HPP