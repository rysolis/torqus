// A libFuzzer entry point for one target of targets.hpp, which
// TORQUS_FUZZ_TARGET names.
#include <cstddef>
#include <cstdint>

#include "targets.hpp"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, std::size_t size) {
  torqus::fuzz::TORQUS_FUZZ_TARGET(data, size);
  return 0;
}
