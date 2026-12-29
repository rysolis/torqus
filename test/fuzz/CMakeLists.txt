# libFuzzer harnesses for the deserializers (Clang only): one fuzz-<target>
# executable per target of targets.hpp, and fuzz-corpus, which writes a valid
# encoding for each to start from. ctest runs every fuzzer for
# TORQUS_FUZZ_SECONDS after fuzz-corpus; see DEVELOPING.md.
set(TORQUS_FUZZ_SECONDS 60 CACHE STRING "How long ctest runs each fuzzer, in seconds")

set(TORQUS_FUZZ_TARGETS
  tlwe trlwe trgsw bootstrap_key key_switch_key public_key tlwe_vector
  enveloped_tlwe secret_span secret_stream)

set(TORQUS_FUZZ_FLAGS -fsanitize=fuzzer,address,undefined
  -fno-sanitize-recover=undefined -fno-omit-frame-pointer)

set(corpus_dir ${CMAKE_CURRENT_BINARY_DIR}/corpus)
set(artifacts_dir ${CMAKE_CURRENT_BINARY_DIR}/artifacts)

add_executable(fuzz-corpus make_corpus.cpp)
target_include_directories(fuzz-corpus PRIVATE ${PROJECT_SOURCE_DIR}/test)
target_link_libraries(fuzz-corpus PRIVATE torqus-libs)

add_test(NAME fuzz-corpus COMMAND fuzz-corpus ${corpus_dir})
set_tests_properties(fuzz-corpus PROPERTIES
  FIXTURES_SETUP fuzz-corpus LABELS fuzz)

foreach(target ${TORQUS_FUZZ_TARGETS})
  add_executable(fuzz-${target} fuzz.cpp)
  target_compile_definitions(fuzz-${target} PRIVATE
    TORQUS_FUZZ_TARGET=fuzz_${target})
  target_compile_options(fuzz-${target} PRIVATE ${TORQUS_FUZZ_FLAGS})
  target_link_options(fuzz-${target} PRIVATE ${TORQUS_FUZZ_FLAGS})
  target_include_directories(fuzz-${target} PRIVATE ${PROJECT_SOURCE_DIR}/test)
  target_link_libraries(fuzz-${target} PRIVATE torqus-libs)

  # libFuzzer writes a failing input under -artifact_prefix but does not
  # create the directory.
  file(MAKE_DIRECTORY ${artifacts_dir}/${target})
  add_test(NAME fuzz-${target}
    COMMAND fuzz-${target} -max_total_time=${TORQUS_FUZZ_SECONDS}
      -artifact_prefix=${artifacts_dir}/${target}/ ${corpus_dir}/${target})
  math(EXPR timeout "${TORQUS_FUZZ_SECONDS} * 2 + 120")
  set_tests_properties(fuzz-${target} PROPERTIES
    FIXTURES_REQUIRED fuzz-corpus LABELS fuzz TIMEOUT ${timeout})
endforeach()
