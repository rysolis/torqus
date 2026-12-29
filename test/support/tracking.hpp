// Copyright 2026 Ryuhei Morita
// SPDX-License-Identifier: Apache-2.0

#ifndef TORQUS_TEST_SUPPORT_TRACKING_HPP
#define TORQUS_TEST_SUPPORT_TRACKING_HPP

#include <boost/math/distributions/normal.hpp>
#include <cassert>
#include <cmath>
#include <concepts>
#include <cstdint>
#include <tuple>
#include <unordered_map>
#include <utility>

#include "torqus/encryptor.hpp"
#include "torqus/key_generation.hpp"
#include "torqus/operation.hpp"
#include "torqus/params.hpp"
#include "torqus/secret_key.hpp"
#include "torqus/utility/analysis/noise.hpp"
#include "torqus/utility/analysis/variance_noise.hpp"

namespace torqus {

// The tests' noise trackers: a worst-case bound (NoisePolicy) and a variance
// (VarianceNoisePolicy) recorded for each ciphertext and key, so a test can
// compare the error it measures against what the policies predict. Fresh
// encryptions and keys are recorded by TrackingEncryptor and the tracking::
// key generation below; an operation's result by Tracked<Op, Tracking>.

struct Tracking {};

// A ciphertext or key is known by the address of its first polynomial's or
// vector's buffer, which stays the same when it is moved.
template <typename T>
const void* identity_of(const T& x) {
  if constexpr (requires { x.a().data(); }) {
    return static_cast<const void*>(x.a().data());
  } else {
    return identity_of(x[0]);
  }
}

// 99% two-sided threshold multiplier for max_i|X_i| over coefficient_count
// independent sigma-subgaussian samples, via the sub-Gaussian tail bound
// P(|X| > t) <= 2*exp(-t^2/(2*sigma^2)) (Assumption 3.11's own tail model --
// see the Bootstrap Noise Bounds wiki page) combined with the Bonferroni
// bound P(max_i|X_i| > t) <= coefficient_count * P(|X| > t). Solving
// coefficient_count * 2*exp(-t^2/(2*sigma^2)) = 0.01 for t/sigma gives the
// multiplier below; reduces to ~3.255 at coefficient_count=1.
inline double subgaussian_bound_for_max_of(uint32_t coefficient_count) {
  double tail_probability = 0.005 / static_cast<double>(coefficient_count);
  return std::sqrt(-2.0 * std::log(tail_probability));
}

// Noise amplitude K for max_i|X_i| over coefficient_count independent
// samples of standard deviation `stddev`, under the (unproven)
// simplification that each sample is exactly Gaussian rather than merely
// sigma-subgaussian. Informational only, never the basis for a pass/fail
// check (use NoiseTrackerInterface::confidence_threshold instead). K is
// defined so that, under that Gaussian simplification, P(max_i|X_i| >= K) <=
// 2^-lambda. The Bonferroni-adjusted multiplier reduces to the ordinary
// single-sample Gaussian z (~2.576) at coefficient_count=1,
// lambda=log2(100) (99% two-sided).
inline double gaussian_amplitude_for_max_of(uint32_t coefficient_count,
                                            double lambda, double stddev) {
  boost::math::normal_distribution<double> standard_normal(0.0, 1.0);
  double tail_probability =
      std::pow(2.0, -lambda) / (2.0 * static_cast<double>(coefficient_count));
  double multiplier = boost::math::quantile(
      boost::math::complement(standard_normal, tail_probability));
  return multiplier * stddev;
}

class NoiseTrackerInterface {
 public:
  virtual ~NoiseTrackerInterface() = default;

  template <typename Ciphertext>
  void update(const Ciphertext& ct, double bound) {
    do_update(identity_of(ct), bound);
  }

  template <typename Ciphertext>
  double get(const Ciphertext& ct) const {
    return do_get(identity_of(ct));
  }

  // For a variance tracker, the 99% confidence threshold on infinity_norm.
  template <typename Ciphertext>
  double confidence_threshold(const Ciphertext& ct,
                              uint32_t coefficient_count) const {
    return subgaussian_bound_for_max_of(coefficient_count) * std::sqrt(get(ct));
  }

 private:
  virtual double do_get(const void*) const = 0;
  virtual void do_update(const void*, double) = 0;
};

// Role only tells the four trackers apart, so that each gets its own slot in
// tracker_slot below.
template <typename Role>
class MapTracker : public NoiseTrackerInterface {
 private:
  void do_update(const void* key, double value) override { db_[key] = value; }

  double do_get(const void* key) const override {
    auto it = db_.find(key);
    assert(it != db_.end());
    return it->second;
  }

  std::unordered_map<const void*, double> db_;
};

// Worst-case bounds of ciphertexts and of keys, and variances of each.
using NoiseTracker = MapTracker<struct NoiseRole>;
using KeyNoiseTracker = MapTracker<struct KeyNoiseRole>;
using VarianceTracker = MapTracker<struct VarianceRole>;
using KeyVarianceTracker = MapTracker<struct KeyVarianceRole>;

// One slot per Tracker type: a ciphertext recorded under several roles keeps
// one value for each.
template <typename Tracker>
inline NoiseTrackerInterface*& tracker_slot() {
  static NoiseTrackerInterface* instance = nullptr;
  return instance;
}

template <typename Tracker>
inline NoiseTrackerInterface* get_tracker_if() {
  NoiseTrackerInterface*& instance = tracker_slot<Tracker>();
  if (!instance) {
    static Tracker tracker;
    instance = &tracker;
  }
  return instance;
}

inline NoiseTrackerInterface* get_noise_tracker_if() {
  return get_tracker_if<NoiseTracker>();
}
inline NoiseTrackerInterface* get_key_noise_tracker_if() {
  return get_tracker_if<KeyNoiseTracker>();
}
inline NoiseTrackerInterface* get_variance_tracker_if() {
  return get_tracker_if<VarianceTracker>();
}
inline NoiseTrackerInterface* get_key_variance_tracker_if() {
  return get_tracker_if<KeyVarianceTracker>();
}

inline void set_noise_tracker_if(NoiseTrackerInterface* impl) {
  tracker_slot<NoiseTracker>() = impl;
}
inline void set_key_noise_tracker_if(NoiseTrackerInterface* impl) {
  tracker_slot<KeyNoiseTracker>() = impl;
}

// Records a fresh encryption under Params: fresh_noise_bound as its bound,
// alpha^2 as its variance.
template <typename Params, typename Ciphertext>
void track_fresh(const Ciphertext& ct) {
  get_noise_tracker_if()->update(ct, fresh_noise_bound<Params>());
  get_variance_tracker_if()->update(
      ct, alpha_of<Params>::value * alpha_of<Params>::value);
}

// Records a key whose ciphertexts were encrypted under Params.
template <typename Params, typename Key>
void track_fresh_key(const Key& key) {
  get_key_noise_tracker_if()->update(key, fresh_noise_bound<Params>());
  get_key_variance_tracker_if()->update(
      key, alpha_of<Params>::value * alpha_of<Params>::value);
}

// An Encryptor under a SecretKey that records each ciphertext it makes.
template <typename Key, typename Engine>
class TrackingEncryptor;

template <typename Params, typename Engine>
class TrackingEncryptor<SecretKey<Params>, Engine> {
 public:
  TrackingEncryptor(const SecretKey<Params>& key, Engine& eng)
      : encryptor_(key, eng) {}

  template <typename Plaintext>
  auto encrypt(const Plaintext& pt) {
    auto ct = encryptor_.encrypt(pt);
    track_fresh<Params>(ct);
    return ct;
  }

 private:
  Encryptor<SecretKey<Params>, Engine> encryptor_;
};

template <typename Params, typename Engine>
TrackingEncryptor(const SecretKey<Params>&, Engine&)
    -> TrackingEncryptor<SecretKey<Params>, Engine>;

// The key generation functions of torqus/key_generation.hpp, recording the keys
// they make.
namespace tracking {

template <typename Lwe, typename Rlwe, typename Decomp, typename LweParams,
          typename RlweParams, typename Engine>
auto generate_bootstrap_key(const SecretKey<LweParams>& lwe_key,
                            const SecretKey<RlweParams>& rlwe_key,
                            Engine& eng) {
  auto bk =
      torqus::generate_bootstrap_key<Lwe, Rlwe, Decomp>(lwe_key, rlwe_key, eng);
  track_fresh_key<RlweParams>(bk);
  return bk;
}

template <typename SrcLwe, typename DstLwe, typename Kst, typename SrcParams,
          typename DstParams, typename Engine>
auto generate_key_switch_key(const SecretKey<SrcParams>& src_key,
                             const SecretKey<DstParams>& dst_key, Engine& eng) {
  auto ksk = torqus::generate_key_switch_key<SrcLwe, DstLwe, Kst>(src_key,
                                                                  dst_key, eng);
  track_fresh_key<DstParams>(ksk);
  return ksk;
}

template <typename Plaintext, uint32_t PkSamples, typename Params,
          typename Engine>
auto generate_public_key(const SecretKey<Params>& key, Engine& eng) {
  auto pk = torqus::generate_public_key<Plaintext, PkSamples>(key, eng);
  for (uint32_t i = 0; i < PkSamples; ++i) {
    track_fresh<Params>(pk[i]);
  }
  return pk;
}

template <typename Lwe, typename Rlwe, typename Decomp, typename Kst,
          typename Engine>
auto generate_keys(Engine& eng) {
  auto keys = torqus::generate_keys<Lwe, Rlwe, Decomp, Kst>(eng);
  track_fresh_key<Rlwe>(keys.eval_key.bootstrap_key());
  track_fresh_key<Lwe>(keys.eval_key.key_switch_key());
  return keys;
}

}  // namespace tracking

namespace tracked_detail {

// Inputs<Op>::of(ct_tracker, key_tracker, args...) reads the values the
// policies take, in their order, off the trackers, for Op::exec_impl's
// arguments args.
template <typename Op>
struct Inputs;

// Two ciphertexts, both noisy.
struct TwoCiphertexts {
  template <typename Lhs, typename Rhs>
  static auto of(const NoiseTrackerInterface* ct,
                 const NoiseTrackerInterface* /*key*/, const Lhs& lhs,
                 const Rhs& rhs) {
    return std::tuple{ct->get(lhs), ct->get(rhs)};
  }
};

template <typename Params>
struct Inputs<torqus::leveled::Add<Params>> : TwoCiphertexts {};

template <typename Params>
struct Inputs<torqus::leveled::Sub<Params>> : TwoCiphertexts {};

template <typename Rlwe, typename Decomp>
struct Inputs<torqus::bootstrap::ExternalProduct<Rlwe, Decomp>>
    : TwoCiphertexts {};

template <typename Rlwe, typename Decomp,
          template <typename, typename> class ExtProd>
struct Inputs<torqus::bootstrap::CMux<Rlwe, Decomp, ExtProd>> {
  template <typename Selector, typename Lhs, typename Rhs>
  static auto of(const NoiseTrackerInterface* ct,
                 const NoiseTrackerInterface* /*key*/, const Selector& selector,
                 const Lhs& lhs, const Rhs& rhs) {
    return std::tuple{ct->get(selector), ct->get(lhs), ct->get(rhs)};
  }
};

template <typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename> class ExtProd>
struct Inputs<torqus::bootstrap::BlindRotate<Lwe, Rlwe, Decomp, ExtProd>> {
  template <typename Tv, typename Amount, typename Key>
  static auto of(const NoiseTrackerInterface* /*ct*/,
                 const NoiseTrackerInterface* key, const Tv& /*tv*/,
                 const Amount& /*amount*/, const Key& bk) {
    return std::tuple{key->get(bk)};
  }
};

template <typename Lwe, typename Rlwe, typename Decomp,
          template <typename, typename> class ExtProd>
struct Inputs<
    torqus::bootstrap::BasicGateBootstrap<Lwe, Rlwe, Decomp, ExtProd>> {
  template <typename Mu, typename Tv, typename Tlwe, typename Key>
  static auto of(const NoiseTrackerInterface* /*ct*/,
                 const NoiseTrackerInterface* key, const Mu& /*mu*/,
                 const Tv& /*tv*/, const Tlwe& /*tlwe*/, const Key& bk) {
    return std::tuple{key->get(bk)};
  }
};

template <typename Src, typename Dst, typename Kst>
struct Inputs<torqus::leveled::KeySwitch<Src, Dst, Kst>> {
  template <typename Ciphertext, typename Key>
  static auto of(const NoiseTrackerInterface* ct,
                 const NoiseTrackerInterface* key, const Ciphertext& src,
                 const Key& ksk) {
    return std::tuple{ct->get(src), key->get(ksk)};
  }
};

}  // namespace tracked_detail

// Op::exec_impl, which with Tracking also records the result's bound and
// variance as NoisePolicy<Op> and VarianceNoisePolicy<Op> compute them from
// the inputs'.
template <typename Op, typename... Feature>
struct Tracked {
  template <typename... Args>
  static auto exec(const Args&... args) {
    auto res = Op::exec_impl(args...);
    if constexpr ((std::same_as<Tracking, Feature> || ...)) {
      using In = tracked_detail::Inputs<Op>;
      get_noise_tracker_if()->update(
          res, std::apply(
                   [](auto... bounds) {
                     return NoisePolicy<Op>::compute(bounds...);
                   },
                   In::of(get_noise_tracker_if(), get_key_noise_tracker_if(),
                          args...)));
      get_variance_tracker_if()->update(
          res, std::apply(
                   [](auto... variances) {
                     return VarianceNoisePolicy<Op>::compute(variances...);
                   },
                   In::of(get_variance_tracker_if(),
                          get_key_variance_tracker_if(), args...)));
    }
    return res;
  }
};

// gate_log2_failure_probability with both inputs' recorded variances.
template <typename Gate, typename Ciphertext>
double tracked_gate_log2_failure_probability(const Ciphertext& lhs,
                                             const Ciphertext& rhs) {
  const auto* tracker = get_variance_tracker_if();
  return gate_log2_failure_probability<Gate>(tracker->get(lhs),
                                             tracker->get(rhs));
}

}  // namespace torqus

#endif  // TORQUS_TEST_SUPPORT_TRACKING_HPP
