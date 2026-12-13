find_package(Boost REQUIRED)

add_executable(noise-histogram noise_histogram/noise_histogram.cpp)
target_link_libraries(noise-histogram PRIVATE torqus-libs Boost::headers)
torqus_use_dev_allocator(noise-histogram)
