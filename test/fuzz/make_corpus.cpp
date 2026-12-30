// Writes one valid encoding per fuzz target, as <dir>/<target>/seed, for the
// fuzzers to start from.
#include <cstddef>
#include <cstdint>
#include <exception>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <random>
#include <span>
#include <sstream>
#include <string>
#include <type_traits>
#include <vector>

#include "torqus/encryptor.hpp"
#include "torqus/key_generation.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/utility/random_generator.hpp"

#include "targets.hpp"

using namespace torqus;
using namespace torqus::fuzz;

namespace {

void write_seed(const std::filesystem::path& dir, const std::string& target,
                std::span<const std::byte> bytes) {
  std::filesystem::create_directories(dir / target);
  std::ofstream os(dir / target / "seed", std::ios::binary);
  os.write(reinterpret_cast<const char*>(bytes.data()),
           static_cast<std::streamsize>(bytes.size()));
}

template <typename T>
void write_value(const std::filesystem::path& dir, const std::string& target,
                 const T& value) {
  write_seed(dir, target, serialize::to_bytes(value));
}

void write_corpus(const std::filesystem::path& dir) {
  // NOLINTNEXTLINE(bugprone-random-generator-seed)
  RandomGenerator<std::mt19937> eng{0};
  SecretKey<Lwe> lwe_key(eng);
  SecretKey<ParamsPack<Rlwe, Decomp>> rlwe_key(eng);
  Encryptor encryptor(lwe_key, eng);

  const Tlwe tlwe = encryptor.encrypt(Torus(1u, 2u));
  auto bk = generate_bootstrap_key<Lwe, Rlwe, Decomp>(lwe_key, rlwe_key, eng);
  auto ksk = generate_key_switch_key<ExtractedLwe<Rlwe>, Lwe, Kst>(
      rlwe_key, lwe_key, eng);
  auto pk =
      generate_public_key<min_public_key_samples<Torus, Lwe::n>>(lwe_key, eng);
  static_assert(std::is_same_v<decltype(bk), Bk>);
  static_assert(std::is_same_v<decltype(ksk), Ksk>);
  static_assert(std::is_same_v<decltype(pk), Pk>);

  write_value(dir, "tlwe", tlwe);
  write_value(dir, "trlwe", Trlwe{});
  write_value(dir, "trgsw", bk[0]);
  write_value(dir, "bootstrap_key", bk);
  write_value(dir, "key_switch_key", ksk);
  write_value(dir, "public_key", pk);
  write_value(dir, "tlwe_vector", TlweVector{tlwe, tlwe, tlwe});

  std::ostringstream enveloped(std::ios::binary);
  serialize::write_enveloped(enveloped, tlwe);
  const std::string env = std::move(enveloped).str();
  write_seed(dir, "enveloped_tlwe",
             std::as_bytes(std::span<const char>(env.data(), env.size())));

  SecretKey<ProductionParams::Lwe> secret(eng);
  std::vector<std::byte> secret_bytes(serialize::secret_size<kSecretLength>());
  serialize::write_secret(std::span<std::byte>(secret_bytes), secret.holder());
  write_seed(dir, "secret_span", secret_bytes);
  write_seed(dir, "secret_stream", secret_bytes);
}

}  // namespace

int main(int argc, char** argv) {
  if (argc != 2) {
    std::cerr << "usage: " << argv[0] << " <corpus dir>\n";
    return 2;
  }
  try {
    write_corpus(argv[1]);
  } catch (const std::exception& e) {
    std::cerr << e.what() << '\n';
    return 1;
  }
  return 0;
}
