import os
import re

from conan import ConanFile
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
        "enable_noise": [True, False],
    }
    default_options = {
        "enable_simd": True,
        "enable_noise": True,
    }

    exports_sources = "CMakeLists.txt", "cmake/*", "include/*", "LICENSE"

    # The version is project(VERSION) in CMakeLists.txt.
    def set_version(self):
        cmake = load(self, os.path.join(self.recipe_folder, "CMakeLists.txt"))
        match = re.search(r"project\([^)]*\bVERSION\s+([0-9.]+)", cmake)
        self.version = match.group(1)

    def package_id(self):
        # Header-only, so settings (os/arch/compiler/build_type) don't
        # affect the package -- nothing here gets compiled. Options are a
        # different story: enable_simd/enable_noise become INTERFACE
        # compile definitions exported via
        # torqusTargets.cmake, so different option values really do
        # produce different installed package content and must stay part
        # of the package_id.
        self.info.settings.clear()

    def layout(self):
        cmake_layout(self)

    def generate(self):
        tc = CMakeToolchain(self)
        tc.variables["BUILD_TESTING"] = False
        # Only affects this repository's own test/tool executables, which
        # the package doesn't build.
        tc.variables["TORQUS_USE_MIMALLOC"] = False
        tc.variables["TORQUS_ENABLE_SIMD"] = bool(self.options.enable_simd)
        tc.variables["TFHE_ENABLE_NOISE"] = bool(self.options.enable_noise)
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
