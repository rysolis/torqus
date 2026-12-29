# A project that uses torqus the way an application would, built by CI's
# consumer job. It builds and runs the README's example program, getting
# torqus in one of these ways (TORQUS_CONSUMER_MODE):
#
#   package       find_package(torqus <version> CONFIG REQUIRED), from a
#                 `cmake --install` prefix or a Conan toolchain
#   fetchcontent  FetchContent from the git repository at TORQUS_SOURCE_DIR,
#                 at commit TORQUS_GIT_TAG
#   subdirectory  add_subdirectory(TORQUS_SOURCE_DIR)
cmake_minimum_required(VERSION 3.22)
project(torqus-consumer LANGUAGES CXX)

set(TORQUS_CONSUMER_MODE "package" CACHE STRING
  "How to get torqus: package, fetchcontent or subdirectory")
set(TORQUS_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../.." CACHE PATH
  "The torqus repository, for its README and version")
set(TORQUS_GIT_TAG "" CACHE STRING "The commit FetchContent checks out")

# BUILD_TESTING is ON here, as in most projects: torqus must still not add its
# own tests to this build.
include(CTest)

file(READ "${TORQUS_SOURCE_DIR}/CMakeLists.txt" torqus_cmakelists)
string(REGEX MATCH "project\\([^)]*VERSION ([0-9.]+)" _ "${torqus_cmakelists}")
set(torqus_version "${CMAKE_MATCH_1}")

if(TORQUS_CONSUMER_MODE STREQUAL "package")
  find_package(torqus ${torqus_version} CONFIG REQUIRED)
elseif(TORQUS_CONSUMER_MODE STREQUAL "fetchcontent")
  include(FetchContent)
  FetchContent_Declare(torqus
    GIT_REPOSITORY "${TORQUS_SOURCE_DIR}"
    GIT_TAG "${TORQUS_GIT_TAG}")
  FetchContent_MakeAvailable(torqus)
elseif(TORQUS_CONSUMER_MODE STREQUAL "subdirectory")
  add_subdirectory("${TORQUS_SOURCE_DIR}" torqus)
else()
  message(FATAL_ERROR "Unknown TORQUS_CONSUMER_MODE: ${TORQUS_CONSUMER_MODE}")
endif()

if(TARGET test-torqus OR TARGET compile-test)
  message(FATAL_ERROR "torqus added its own tests to the consumer's build")
endif()

# The README's first C++ code block, as it is.
file(READ "${TORQUS_SOURCE_DIR}/README.md" readme)
string(REGEX MATCH "```cpp\n([^`]*)```" _ "${readme}")
if(NOT CMAKE_MATCH_1)
  message(FATAL_ERROR "No C++ code block in ${TORQUS_SOURCE_DIR}/README.md")
endif()
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/readme_example.cpp" "${CMAKE_MATCH_1}")

add_executable(readme-example "${CMAKE_CURRENT_BINARY_DIR}/readme_example.cpp")
target_link_libraries(readme-example PRIVATE torqus::torqus)
target_compile_options(readme-example PRIVATE -Wall -Wextra -Werror)
add_test(NAME readme-example COMMAND readme-example)
