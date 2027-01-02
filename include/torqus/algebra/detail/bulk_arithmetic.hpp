// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_ALGEBRA_DETAIL_BULK_ARITHMETIC_HPP
#define TORQUS_ALGEBRA_DETAIL_BULK_ARITHMETIC_HPP

#include <cstddef>

#include "torqus/algebra/detail/storage_traits.hpp"

namespace torqus {

// Element-by-element add/sub over the raw storage of a Poly<T, Size> or
// Vector<T, Size>, with T's own += and -=. The loops work on raw pointers,
// not through Poly/Vector's element proxies, so the compiler can vectorize
// them.
template <typename T>
void bulk_add_assign(typename storage_traits<T>::raw_value_type* dst,
                     const typename storage_traits<T>::raw_value_type* src,
                     std::size_t n) {
  for (std::size_t i = 0; i < n; ++i) {
    T lhs = storage_traits<T>::load(dst[i]);
    lhs += storage_traits<T>::load(src[i]);
    dst[i] = storage_traits<T>::store(lhs);
  }
}

template <typename T>
void bulk_sub_assign(typename storage_traits<T>::raw_value_type* dst,
                     const typename storage_traits<T>::raw_value_type* src,
                     std::size_t n) {
  for (std::size_t i = 0; i < n; ++i) {
    T lhs = storage_traits<T>::load(dst[i]);
    lhs -= storage_traits<T>::load(src[i]);
    dst[i] = storage_traits<T>::store(lhs);
  }
}

}  // namespace torqus

#endif  // TORQUS_ALGEBRA_DETAIL_BULK_ARITHMETIC_HPP
