cmake_minimum_required(VERSION 3.22)
# --------------------------------------------
# Project
# --------------------------------------------
set(PROJECT_NAME torqus)
project(${PROJECT_NAME} VERSION 0.8.1 LANGUAGES CXX)
set(WORKING_DIR ${CMAKE_CURRENT_SOURCE_DIR})

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

include(GNUInstallDirs)

# --------------------------------------------
# Library
# --------------------------------------------

add_library(torqus-libs INTERFACE)
add_library(torqus::torqus ALIAS torqus-libs)

# CMAKE_CXX_STANDARD above only sets the default for targets in *this*
# build -- an installed torqus::torqus needs its own usage requirement so a
# consumer that hasn't set C++20 itself still gets it (this header-only
# library uses concepts/ranges throughout).
target_compile_features(torqus-libs INTERFACE cxx_std_20)

target_include_directories(torqus-libs
  INTERFACE
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
)

# --------------------------------------------
# Allocator
# --------------------------------------------
# torqus-libs does not change the allocator of the programs that use it:
# which allocator a process uses is the application's decision, and a
# library replacing it breaks processes that mix allocators (for example a
# plugin loaded into a host that allocates with another one).
#
# torqus/algebra/container.hpp heap-allocates a buffer per Poly/Vector (see
# Container::storage_), so a fast allocator such as mimalloc does speed
# torqus up; an application that wants that links mimalloc into its own
# executable. TORQUS_USE_MIMALLOC does exactly that for this repository's
# own test and tool executables (torqus_use_dev_allocator below), never for
# torqus-libs. Not available under Emscripten, which brings its own.
option(TORQUS_USE_MIMALLOC "Link mimalloc into this repository's own test and tool executables" ON)

set(TORQUS_MIMALLOC_FOUND OFF)
if(TORQUS_USE_MIMALLOC AND NOT EMSCRIPTEN)
  find_package(mimalloc CONFIG QUIET)
  if(mimalloc_FOUND)
    set(TORQUS_MIMALLOC_FOUND ON)
    message(STATUS "mimalloc found: linking it into torqus's own test and tool executables")
  else()
    message(STATUS "mimalloc not found: torqus's own test and tool executables use the system allocator (install libmimalloc-dev, or the mimalloc Homebrew formula, to enable)")
  endif()
endif()

# Internal to this repository, not an API: a function defined here can be
# called from a project that pulls torqus in with add_subdirectory() or
# FetchContent, but TORQUS_MIMALLOC_FOUND is only visible inside torqus's
# own directories, so there the call would silently do nothing. It stops
# with an error instead.
function(torqus_use_dev_allocator target)
  cmake_path(IS_PREFIX CMAKE_CURRENT_FUNCTION_LIST_DIR "${CMAKE_CURRENT_SOURCE_DIR}"
             NORMALIZE called_from_torqus)
  if(NOT called_from_torqus)
    message(FATAL_ERROR
      "torqus_use_dev_allocator() is internal to torqus's own tests and tools. "
      "To use mimalloc, link it into your executable yourself:\n"
      "  find_package(mimalloc CONFIG REQUIRED)\n"
      "  target_link_libraries(${target} PRIVATE mimalloc)")
  endif()
  if(TORQUS_MIMALLOC_FOUND)
    target_link_libraries(${target} PRIVATE mimalloc)
  endif()
endfunction()

# --------------------------------------------
# SIMD lane
# --------------------------------------------
# torqus/algebra/detail/simd_ops.hpp picks its NEON vs. scalar Lane strategy at
# compile time from __ARM_NEON (compiler-predefined on NEON-capable
# targets) together with TORQUS_DISABLE_SIMD, which this option controls --
# OFF forces every torqus-libs consumer (this repo's own tests, or any
# downstream native/example N-API/WASM build) onto the portable scalar path even
# when the compiler could do NEON. Useful to
# A/B the NEON add/sub path, or as an escape hatch if it ever misbehaves on
# a given toolchain.
option(TORQUS_ENABLE_SIMD "Use ARM NEON vector instructions for Poly/Vector add-sub where available (torqus/algebra/detail/simd_ops.hpp)" ON)

if(NOT TORQUS_ENABLE_SIMD)
  target_compile_definitions(torqus-libs INTERFACE TORQUS_DISABLE_SIMD)
endif()

include(CheckCXXSourceCompiles)
check_cxx_source_compiles("
#if !defined(__ARM_NEON)
#error no NEON
#endif
int main() { return 0; }
" TORQUS_HAS_ARM_NEON)

if(TORQUS_ENABLE_SIMD AND TORQUS_HAS_ARM_NEON)
  message(STATUS "SIMD lane for Poly/Vector add-sub (ModInt/ModTorus): NEON (uint32x4, width 4)")
elseif(TORQUS_HAS_ARM_NEON)
  message(STATUS "SIMD lane for Poly/Vector add-sub (ModInt/ModTorus): Scalar (width 1) -- NEON available but disabled via -DTORQUS_ENABLE_SIMD=OFF")
else()
  message(STATUS "SIMD lane for Poly/Vector add-sub (ModInt/ModTorus): Scalar (width 1, __ARM_NEON not defined)")
endif()

# --------------------------------------------
# Fresh-encryption noise
# --------------------------------------------
# torqus/params.hpp's alpha_of<Params> is a param set's
# noise_params<AlphaBits>::alpha (0 if none was mixed in), the standard
# deviation tlwe_cryptor.hpp/trlwe_cryptor.hpp/trgsw_cryptor.hpp sample
# Gaussian noise with at encryption. ON defines
# TORQUS_INSECURE_DISABLE_NOISE for every torqus-libs consumer, which makes
# alpha_of<Params>::value 0 for every Params: ciphertexts carry no noise and
# give no security. For debugging only.
option(TORQUS_INSECURE_DISABLE_NOISE "Encrypt without noise, for debugging: ciphertexts give no security" OFF)

if(TORQUS_INSECURE_DISABLE_NOISE)
  message(WARNING "TORQUS_INSECURE_DISABLE_NOISE is ON: torqus encrypts without noise, and its ciphertexts give no security")
  target_compile_definitions(torqus-libs INTERFACE TORQUS_INSECURE_DISABLE_NOISE)
endif()

# --------------------------------------------
# Threading
# --------------------------------------------
# torqus/utility/thread_pool.hpp (detail::ThreadPool) is std::thread-based.
# Not linked under Emscripten -- a wasm consumer that wants a
# thread pool sizes and configures it on its own build's terms (e.g.
# -pthread / -sPROXY_TO_PTHREAD), which is outside this header-only
# library's own build.
if(NOT EMSCRIPTEN)
  set(THREADS_PREFER_PTHREAD_FLAG ON)
  find_package(Threads REQUIRED)
  target_link_libraries(torqus-libs INTERFACE Threads::Threads)
endif()

# --------------------------------------------
# Install / package export (Conan, vcpkg, find_package(torqus))
# --------------------------------------------
# torqus-libs is header-only, so packaging it is just: install the headers,
# then export torqus-libs under the public name torqus::torqus so a consumer's
# find_package(torqus CONFIG) + target_link_libraries(... torqus::torqus) sees
# the same include dirs + Threads usage requirement set up
# above. Skipped under Emscripten -- a wasm build isn't something a native
# find_package(torqus) consumer would ever link against, and this repo
# doesn't produce one itself (downstream consumers building torqus under
# Emscripten do so via the plain CMake/Conan/vcpkg paths above instead).
if(NOT EMSCRIPTEN)
  set_target_properties(torqus-libs PROPERTIES EXPORT_NAME torqus)

  install(TARGETS torqus-libs EXPORT torqusTargets)

  install(DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}/include/
    DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}
  )

  install(EXPORT torqusTargets
    FILE torqusTargets.cmake
    NAMESPACE torqus::
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/torqus
  )

  include(CMakePackageConfigHelpers)

  configure_package_config_file(
    ${CMAKE_CURRENT_SOURCE_DIR}/cmake/torqusConfig.cmake.in
    ${CMAKE_CURRENT_BINARY_DIR}/torqusConfig.cmake
    INSTALL_DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/torqus
  )

  # Semantic versioning: a 0.y.z release is compatible only within the
  # same minor version, and from 1.0 on within the same major version.
  # CMake 4.4+ implements exactly that as SemanticVersion; older CMake gets
  # the equivalent mode for the current major version.
  if(CMAKE_VERSION VERSION_GREATER_EQUAL 4.4)
    set(TORQUS_VERSION_COMPATIBILITY SemanticVersion)
  elseif(PROJECT_VERSION_MAJOR EQUAL 0)
    set(TORQUS_VERSION_COMPATIBILITY SameMinorVersion)
  else()
    set(TORQUS_VERSION_COMPATIBILITY SameMajorVersion)
  endif()

  # Header-only and not tied to any particular ABI, so consumers on a
  # different architecture/compiler than the one that ran `install` can
  # still use this config -- ARCH_INDEPENDENT skips the arch check
  # write_basic_package_version_file would otherwise add.
  write_basic_package_version_file(
    ${CMAKE_CURRENT_BINARY_DIR}/torqusConfigVersion.cmake
    VERSION ${PROJECT_VERSION}
    COMPATIBILITY ${TORQUS_VERSION_COMPATIBILITY}
    ARCH_INDEPENDENT
  )

  install(FILES
    ${CMAKE_CURRENT_BINARY_DIR}/torqusConfig.cmake
    ${CMAKE_CURRENT_BINARY_DIR}/torqusConfigVersion.cmake
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/torqus
  )
endif()

# --------------------------------------------
# test
# --------------------------------------------
# PROJECT_IS_TOP_LEVEL keeps this repo's own test suite (GoogleTest, Boost,
# mimalloc, ...) from being pulled into a consumer's build just because the
# consumer also has BUILD_TESTING set -- add_subdirectory()/FetchContent()
# only builds torqus's tests when torqus itself is configured directly.
if(BUILD_TESTING AND PROJECT_IS_TOP_LEVEL)
  enable_testing()
  add_subdirectory(test)
endif()
# --------------------------------------------
# fuzzers
# --------------------------------------------
option(TORQUS_BUILD_FUZZERS "Build the libFuzzer harnesses under test/fuzz/ (Clang only)" OFF)

if(TORQUS_BUILD_FUZZERS AND PROJECT_IS_TOP_LEVEL)
  enable_testing()
  add_subdirectory(test/fuzz)
endif()

# --------------------------------------------
# tools
# --------------------------------------------
option(TORQUS_BUILD_TOOLS "Build developer tools under tools/ (needs Boost)" OFF)

if(TORQUS_BUILD_TOOLS AND PROJECT_IS_TOP_LEVEL)
  add_subdirectory(tools)
endif()
