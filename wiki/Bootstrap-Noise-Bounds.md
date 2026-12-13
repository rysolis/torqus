# Bootstrap Noise Bounds

[日本語版](Bootstrap-Noise-Bounds-ja)

This page explains how torqus predicts the noise of a bootstrapped gate
circuit, how it turns that prediction into a decryption failure
probability, and how the prediction compares with measured noise. The
main [README](https://github.com/rysolis/torqus#bootstrap-noise-bounds)
has the short summary.

All formulas are the average-case results of Chillotti et al., "TFHE:
Fast Fully Homomorphic Encryption over the Torus"
([eprint 2018/421](https://eprint.iacr.org/2018/421)), specialized to
k=1. Numbers below use the 128-bit parameter set:

| Lwe n | Lwe alpha | Rlwe N | Rlwe alpha | Bg | l | KeySwitch K | t |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 630 | 2⁻¹⁵ | 1024 | 2⁻²⁵ | 16 | 7 | 2 | 11 |

## Where a gate can fail

A gate such as `HomAnd` adds its two Lwe inputs (plus a constant), then
runs `GateBootstrap`, which first switches every coefficient of that sum
to a multiple of 1/(2N) and then blind-rotates by the resulting phase.
The gate decrypts correctly when that phase lies within the gate's
**margin** of its ideal value. So the variance that matters is the one at
the **next bootstrap's input**:

```
Var_in = c1² · Var(input 1) + c2² · Var(input 2) + Var_modswitch
```

| Gate | Linear part | c1², c2² | Margin |
| --- | --- | --- | --- |
| AND / OR / AND-NOT | c1 ± c2 ± 1/8 | 1, 1 | 1/8 |
| XOR | 2 · (c1 + c2) | 4, 4 | 1/4 |

Bits are encoded as {0, 1/4}. The output noise of `GateBootstrap`
itself does not decide anything; it only feeds the next gate's input.

Bootstrapping discards its input's noise, so from the second layer of a
circuit on, every gate input is a previous gate's output (after
`GateBootstrap` and `KeySwitch`) and has the same variance at any depth.
That steady state decides the failure rate of the whole circuit. (Fresh
encryptions in the first layer have variance alpha² = 2⁻³⁰, far smaller.)

## Variance of each step

`VarianceNoisePolicy<Op>`
([`variance_noise.hpp`](https://github.com/rysolis/torqus/blob/main/include/tfhe/utility/analysis/variance_noise.hpp))
implements one formula per operation. Under the `Tracking` feature,
`Runtime` and `Evaluator` evaluate them automatically and record the
result for every ciphertext.

| Step | Variance added | Source |
| --- | --- | --- |
| GateBootstrap (= BlindRotate) | n · (2·l·N·β²·Var(BK) + (1+N)·ε²) | Thm 4.3 / 6.2, Lemma 3.16 |
| KeySwitch | N·t·(K/2)²·Var(KSK) + N·ε_KS² | Thm 4.1 |
| Modulus switch to Z/2N | (n+1) · (1/(4N))² | Section 6.1 |

Here β = Bg/2 and ε = 1/(2·Bg^l) for the gadget, and ε_KS = 1/(2·K^t)
for the key switch. Two points differ from the paper's text:

- **KeySwitch base.** The paper decomposes in binary. torqus allows any
  base K and uses balanced digits in [-K/2, K/2), so the digit bound is
  K/2. The paper's binary case is K=2.
- **Digit variance convention.** Like the paper, each digit's variance is
  bounded by the square of its magnitude bound (β², (K/2)²), and each
  rounding error's variance by ε². These are upper bounds: a uniform
  digit in [-B/2, B/2) has variance about B²/12, and a uniform rounding
  error has variance ε²/3. The predictions are therefore conservative.

For the 128-bit set:

| Term | Variance | σ |
| --- | --- | --- |
| GateBootstrap, key noise | 2^-20.9 | 7.2×10⁻⁴ |
| GateBootstrap, rounding | 2^-38.7 | 1.5×10⁻⁶ |
| KeySwitch, key noise | 2^-16.5 | 3.2×10⁻³ |
| KeySwitch, rounding (t=11) | 2^-14.0 | 7.8×10⁻³ |
| **Gate output** | **2^-13.8** | **8.5×10⁻³** |
| Modulus switch | 2^-14.7 | 6.1×10⁻³ |
| **AND input** (2·out + modswitch) | 2^-12.4 | 1.35×10⁻² |
| **XOR input** (8·out + modswitch) | 2^-10.7 | 2.48×10⁻² |

The key switch's rounding term dominates (about 85% of the gate output
variance). Raising t shrinks it by a factor of K² per extra digit.

## From variance to failure probability

Under the paper's Independence Heuristic (Assumption 3.11) the phase
error is a sum of many independent zero-mean terms and is treated as
Gaussian. A gate fails when the error reaches its margin:

```
log2 p_fail = log2 erfc(margin / (σ_in · √2))
```

`log2_failure_probability(variance, margin)` computes this, switching to
erfc's asymptotic expansion where erfc would underflow a double.

| Function | Use |
| --- | --- |
| `steady_state_gate_log2_failure_probability<Gate, Kst>()` | From the parameter sets alone: the circuit-wide failure rate. |
| `gate_log2_failure_probability<Gate>(var1, var2)` | From given input variances. |
| `tracked_gate_log2_failure_probability<Gate>(ct1, ct2)` | From the variances the tracker recorded for two ciphertexts. |
| `gate_output_variance<Lwe, Rlwe, Decomp, Kst>()` | Gate output variance from the parameter sets. |
| `modswitch_variance<Lwe, Rlwe>()` | Modulus-switch term. |

For the 128-bit set:

| Gate | Margin | σ at next bootstrap input | log2 p_fail |
| --- | --- | --- | --- |
| AND / OR / AND-NOT | 1/8 | 1.348×10⁻² | −65.6 |
| XOR | 1/4 | 2.478×10⁻² | −77.1 |

Whether that is enough depends on the failure rate your application can
tolerate; compare against it (for example 2⁻⁶⁴ or 2⁻¹²⁸) when choosing
parameters.

## Measured noise

`noise-histogram` (built with `-DTORQUS_BUILD_TOOLS=ON`) bootstraps
independent gate outputs and records two errors: each gate output's, and
the next bootstrap input's after combining two fresh outputs and
switching the modulus. `plot_noise_histogram.py` draws both histograms
with the predicted Gaussian and the margin.

```sh
<build-dir>/tools/noise-histogram <and|or|and_not|xor> <samples> out.csv [seed]
python3 tools/noise_histogram/plot_noise_histogram.py out.csv [out.png]
```

Each sample costs two bootstraps (about 12 s of CPU each on the development
machine; the tool runs them on all cores). The parameter set is
fixed at the top of `tools/noise_histogram/noise_histogram.cpp`.
The [Noise Histogram workflow](https://github.com/rysolis/torqus/actions/workflows/noise-histogram.yml)
runs it for AND and XOR with 200 samples each whenever a change that can
affect the noise lands on main (the sampling is deterministic for a given
seed, so the result changes only when the code does). It uploads the CSV
and PNG as artifacts and fails if a sample reaches the margin or the
measured mean square error exceeds the predicted variance.

1000 independent AND samples (2000 gate outputs), seed 0:

| Stage | Predicted σ | Measured σ | Measured mean | Max error |
| --- | --- | --- | --- | --- |
| Gate output | 8.5×10⁻³ | 3.6×10⁻³ | −1.32×10⁻³ (s.e. 0.08×10⁻³) | 1.5×10⁻² |
| Next bootstrap input | 1.35×10⁻² | 5.6×10⁻³ | −2.68×10⁻³ | 2.1×10⁻² |

No sample reached the margin of 0.125. The histograms are single-peaked
and lie well inside the predicted Gaussian; measured σ is about 1/2.4 of
the prediction, as expected from the conservative digit-variance
convention above.

### Key-dependent offset

The mean error is not zero, and it changes with the key:

| Seed (key) | Gate output mean |
| --- | --- |
| 0 | −1.32×10⁻³ ± 0.08×10⁻³ |
| 1 | +0.73×10⁻³ ± 0.32×10⁻³ |
| 2 | +0.79×10⁻³ ± 0.31×10⁻³ |

Balanced digits in [-K/2, K/2) have mean −1/2 rather than 0 (for K=2 the
digits are {−1, 0}). The key-switch key's errors e_ij are fixed once the
key is generated, so the term Σ d_ij · e_ij has a mean of −½ · Σ e_ij,
a constant for that key of typical size ½ · √(N·t) · γ ≈ 1.6×10⁻³,
which matches the measurements. Over random keys this offset is part of
the predicted variance (E[d²] = Var(d) + E[d]²), so the failure
probability above is not understated; for one fixed key it eats into the
margin on one side. A decomposition whose digits have mean zero would
remove it.

## What the tests check

The operation tests (`gate_bootstrap_test.cpp`, `key_switch_test.cpp`,
`cmux_test.cpp`, ...) check each result against two things: the
worst-case bound of `NoisePolicy<Op>`
([`noise.hpp`](https://github.com/rysolis/torqus/blob/main/include/tfhe/utility/analysis/noise.hpp)),
and a single-sample 99% threshold derived from the predicted variance.
That threshold, `confidence_threshold`
([`tracker_if.hpp`](https://github.com/rysolis/torqus/blob/main/include/tfhe/utility/analysis/tracker_if.hpp)),
uses the sub-Gaussian tail bound P(|X| > t) ≤ 2·exp(−t²/(2σ²)) with a
union bound over the coefficients, which follows from Assumption 3.11
without assuming exact normality. `gaussian_amplitude_for_max_of` prints
the corresponding Gaussian estimate for comparison only. These checks
catch a broken operation or formula; they do not judge whether a
parameter set is good enough. Use the failure probability above for
that.

## Limitations

- The variance formulas are upper bounds under the Independence
  Heuristic, not exact predictions.
- The failure probability treats the phase error as exactly Gaussian.
- Noise of public-key encryption (a sum of several encryptions of zero)
  is not covered here.
- The key-dependent offset above is not modelled per key.
