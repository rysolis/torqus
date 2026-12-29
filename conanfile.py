import os
import re

from conan import ConanFile
from conan.tools.build import check_min_cppstd
from conan.tools.cmake import CMake, CMakeToolchain, CMakeDeps, cmake_layout
from conan.tools.files import load


class TorqusConan(ConanFile):
    name = "torqus"
    license = "Apache-2.0"
    url = "https://github.com/rysolis/torqus"
    description = "A C++20 TFHE library (leveled arithmetic, gate bootstrapping)"
    topics = ("tfhe", "fhe", "homomorphic-encryption", "cryptography")

    settings = "os", "arch", "compiler", "build_type"
    package_type = "header-library"
    no_copy_source = True

    options = {
        "enable_simd": [True, False],
    }
    default_options = {
        "enable_simd": True,
    }

    exports_sources = "CMakeLists.txt", "cmake/*", "include/*", "LICENSE"

    # The version is project(VERSION) in CMakeLists.txt.
    def set_version(self):
        cmake = load(self, os.path.join(self.recipe_folder, "CMakeLists.txt"))
        match = re.search(r"project\([^)]*\bVERSION\s+([0-9.]+)", cmake)
        self.version = match.group(1)

    def package_id(self):
        # Header-only, so settings (os/arch/compiler/build_type) don't
        # affect the package -- nothing here gets compiled. enable_simd does:
        # it becomes an INTERFACE compile definition exported via
        # torqusTargets.cmake, so it stays part of the package_id.
        self.info.settings.clear()

    # CMakeDeps does not pass on torqus's cxx_std_20, so a consumer's profile
    # must set compiler.cppstd to 20 or later.
    def validate(self):
        check_min_cppstd(self, 20)

    def layout(self):
        cmake_layout(self)

    def generate(self):
        tc = CMakeToolchain(self)
        tc.variables["BUILD_TESTING"] = False
        # Only affects this repository's own test/tool executables, which
        # the package doesn't build.
        tc.variables["TORQUS_USE_MIMALLOC"] = False
        tc.variables["TORQUS_ENABLE_SIMD"] = bool(self.options.enable_simd)
        tc.generate()
        CMakeDeps(self).generate()

    def build(self):
        cmake = CMake(self)
        cmake.configure()
        cmake.build()

    def package(self):
        cmake = CMake(self)
        cmake.install()

    def package_info(self):
        self.cpp_info.set_property("cmake_file_name", "torqus")
        self.cpp_info.set_property("cmake_target_name", "torqus::torqus")
        self.cpp_info.libdirs = []
        self.cpp_info.bindirs = []
        # The same usage requirements torqusTargets.cmake gives, which
        # CMakeDeps does not read.
        if not self.options.enable_simd:
            self.cpp_info.defines = ["TORQUS_DISABLE_SIMD"]
        if self.settings.os in ("Linux", "FreeBSD"):
            self.cpp_info.system_libs = ["pthread"]
