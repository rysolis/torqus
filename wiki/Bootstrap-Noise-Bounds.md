# Bootstrap Noise Bounds

[日本語版](Bootstrap-Noise-Bounds-ja)

This page explains how torqus predicts the noise of a circuit of
bootstrapped gates, how it turns that prediction into a decryption
failure probability, and how the prediction compares with measured
noise. The [README](https://github.com/rysolis/torqus#bootstrap-noise-bounds)
has a short summary, and [Noise Histograms](Noise-Histograms) shows the
latest measurements on main.

All formulas are the average-case results of Chillotti et al., "TFHE:
Fast Fully Homomorphic Encryption over the Torus"
([eprint 2018/421](https://eprint.iacr.org/2018/421)), specialized to
k=1. The numbers on this page are for the 128-bit parameter set:

| Lwe n | Lwe alpha | Rlwe N | Rlwe alpha | Bg | l | KeySwitch K | t |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 630 | 2⁻¹⁵ | 1024 | 2⁻²⁵ | 16 | 7 | 2 | 11 |

## Where a gate can fail

Bits are encoded on the torus as 0 and 1/4. A gate such as `HomAnd` adds
a linear combination of its two Lwe inputs and a constant, then runs
`GateBootstrap` on the sum. `GateBootstrap` first rounds every
coefficient to a multiple of 1/(2N) (the modulus switch), then
blind-rotates by the resulting phase. The gate decrypts correctly as long
as that phase stays within the gate's **margin** of its ideal value. The
variance that decides failure is therefore the one at the **next
bootstrap's input**:

```
Var_in = c1² · Var(input 1) + c2² · Var(input 2) + Var_modswitch
```

| Gate | Linear part | c1², c2² | Margin |
| --- | --- | --- | --- |
| AND / OR / AND-NOT | c1 ± c2 ± 1/8 | 1, 1 | 1/8 |
| XOR | 2 · (c1 + c2) | 4, 4 | 1/4 |

The noise of a gate's own output decides nothing by itself; it only
flows into the input of the next gate.

Bootstrapping discards the noise of its input. From the second layer of
a circuit on, every gate input is therefore the output of an earlier
gate (after `GateBootstrap` and `KeySwitch`), with the same variance at
any depth. This steady state decides the failure rate of the whole
circuit. Fresh encryptions in the first layer have variance
alpha² = 2⁻³⁰, which is far smaller.

## Variance of each step

`VarianceNoisePolicy<Op>`
([`variance_noise.hpp`](https://github.com/rysolis/torqus/blob/main/include/tfhe/utility/analysis/variance_noise.hpp))
implements one formula per operation. With the `Tracking` feature
enabled, `Runtime` and `Evaluator` evaluate them automatically and record
the result for every ciphertext.

| Step | Variance added | Source |
| --- | --- | --- |
| GateBootstrap (= BlindRotate) | n · (2·l·N·β²·Var(BK) + (1+N)·ε²) | Thm 4.3 / 6.2, Lemma 3.16 |
| KeySwitch | N·t·(K/2)²·Var(KSK) + N·ε_KS² | Thm 4.1 |
| Modulus switch to Z/2N | (n+1) · (1/(4N))² | Section 6.1 |

Var(BK) = (Rlwe alpha)² and Var(KSK) = (Lwe alpha)² are the noise
variances of the bootstrap key and the key-switch key. β = Bg/2 and
ε = 1/(2·Bg^l) belong to the gadget decomposition, and
ε_KS = 1/(2·K^t) to the key switch. torqus differs from the paper's text
in two places:

- **KeySwitch base.** The paper decomposes in binary. torqus allows any
  base K and uses balanced digits in [-K/2, K/2), so each digit is
  bounded by K/2. The paper's binary decomposition is the case K=2.
- **Digit variance.** Like the paper, torqus bounds each digit's variance
  by the square of its magnitude bound (β², (K/2)²), and each rounding
  error's variance by ε². These are upper bounds: a uniform digit in
  [-B/2, B/2) has variance about B²/12, and a uniform rounding error has
  variance ε²/3. The predictions are therefore conservative.

For the 128-bit set:

| Term | Variance | σ |
| --- | --- | --- |
| GateBootstrap, key noise | 2^-20.9 | 7.2×10⁻⁴ |
| GateBootstrap, rounding | 2^-38.7 | 1.5×10⁻⁶ |
| KeySwitch, key noise | 2^-16.5 | 3.2×10⁻³ |
| KeySwitch, rounding (t=11) | 2^-14.0 | 7.8×10⁻³ |
| **Gate output** | **2^-13.8** | **8.5×10⁻³** |
| Modulus switch | 2^-14.7 | 6.1×10⁻³ |
| **AND input** (2·output + modulus switch) | 2^-12.4 | 1.35×10⁻² |
| **XOR input** (8·output + modulus switch) | 2^-10.7 | 2.48×10⁻² |

The key switch's rounding term dominates, at about 85% of the gate
output variance. Each extra key-switch digit (t + 1) divides it by K².

## From variance to failure probability

Under the paper's Independence Heuristic (Assumption 3.11), the phase
error is a sum of many independent zero-mean terms, and is treated as
Gaussian. A gate fails when the error reaches its margin:

```
log2 p_fail = log2 erfc(margin / (σ_in · √2))
```

`log2_failure_probability(variance, margin)` computes this. Where erfc
would underflow a double, it switches to erfc's asymptotic expansion.

| Function | Use |
| --- | --- |
| `steady_state_gate_log2_failure_probability<Gate, Kst>()` | The circuit-wide failure rate, from the parameter sets alone. |
| `gate_log2_failure_probability<Gate>(var1, var2)` | The failure rate for given input variances. |
| `tracked_gate_log2_failure_probability<Gate>(ct1, ct2)` | The failure rate from the variances the tracker recorded for two ciphertexts. |
| `gate_output_variance<Lwe, Rlwe, Decomp, Kst>()` | The gate output variance, from the parameter sets. |
| `modswitch_variance<Lwe, Rlwe>()` | The modulus-switch term. |

For the 128-bit set:

| Gate | Margin | σ at next bootstrap input | log2 p_fail |
| --- | --- | --- | --- |
| AND / OR / AND-NOT | 1/8 | 1.348×10⁻² | −65.6 |
| XOR | 1/4 | 2.478×10⁻² | −77.1 |

Whether this is enough depends on the failure rate your application can
tolerate. When choosing parameters, compare against that rate (for
example 2⁻⁶⁴ or 2⁻¹²⁸).

## Measured noise

`noise-histogram` (built with `-DTORQUS_BUILD_TOOLS=ON`) bootstraps
independent gate outputs and records two errors for each sample: the
error of a gate output, and the error at the next bootstrap's input
after two fresh outputs are combined by the gate's linear part and
modulus-switched. `plot_noise_histogram.py` draws both as histograms,
with the predicted Gaussian and the margin overlaid.

```sh
<build-dir>/tools/noise-histogram <and|or|and_not|xor> <samples> out.csv [seed]
python3 tools/noise_histogram/plot_noise_histogram.py out.csv [out.png]
```

Each sample costs two bootstraps (about 12 s of CPU each on the
development machine; the tool runs them on all cores). The parameter set
is fixed at the top of
[`noise_histogram.cpp`](https://github.com/rysolis/torqus/blob/main/tools/noise_histogram/noise_histogram.cpp).

The [Noise Histogram workflow](https://github.com/rysolis/torqus/actions/workflows/noise-histogram.yml)
runs the tool for AND and XOR with 200 samples each, whenever a change
that can affect the noise lands on main, and publishes the result to
[Noise Histograms](Noise-Histograms). The sampling is deterministic for a
given seed, so the result changes only when the code does. The workflow
fails if a sample reaches the margin, or if the measured mean square
error exceeds the predicted variance.

### Reading the histograms

Each image has two panels, and the title gives the predicted failure
probability as a power of two.

- **Left, "gate output":** the error of one gate output.
- **Right, "next bootstrap input":** the error that decides failure. The
  red dashed lines mark the margin.
- **Bars** are the measured errors, normalized so their area is 1. The
  **curve** is a zero-mean Gaussian with the predicted σ.

The bars should be a single peak lying inside the curve. Since the
prediction is an upper bound, the measured spread is normally narrower
than the curve. Bars wider than the curve mean the prediction
underestimates the real noise, and the failure probability in the title
cannot be trusted. Two peaks, or a cluster of outliers, point to a broken
operation. A peak slightly off zero is expected (see
[Key-dependent offset](#key-dependent-offset) below).

The failure probability in the title is computed from the prediction,
not measured: a few hundred samples cannot observe a rate like 2⁻⁶⁰. What
the histograms check is that the prediction is not optimistic; once that
holds, the predicted failure probability is what to judge the parameters
by.

### A longer run

1000 independent AND samples (2000 gate outputs), seed 0:

| Stage | Predicted σ | Measured σ | Measured mean | Max error |
| --- | --- | --- | --- | --- |
| Gate output | 8.5×10⁻³ | 3.6×10⁻³ | −1.32×10⁻³ (s.e. 0.08×10⁻³) | 1.5×10⁻² |
| Next bootstrap input | 1.35×10⁻² | 5.6×10⁻³ | −2.68×10⁻³ | 2.1×10⁻² |

No sample reached the margin of 0.125. The histograms are single-peaked
and lie well inside the predicted Gaussian. Measured σ is about 1/2.4 of
the prediction, as expected from the conservative digit variance above.

### Key-dependent offset

The mean error is not zero, and it changes with the key:

| Seed (key) | Gate output mean |
| --- | --- |
| 0 | −1.32×10⁻³ ± 0.08×10⁻³ |
| 1 | +0.73×10⁻³ ± 0.32×10⁻³ |
| 2 | +0.79×10⁻³ ± 0.31×10⁻³ |

Balanced digits in [-K/2, K/2) have mean −1/2 rather than 0 (for K=2
the digits are {−1, 0}). The errors e_ij of the key-switch key are fixed
once the key is generated, so the term Σ d_ij · e_ij has mean
−½ · Σ e_ij: a constant for that key. With γ = Lwe alpha, the standard
deviation of e_ij, its typical size is ½ · √(N·t) · γ ≈ 1.6×10⁻³, which
matches the measurements. Over random keys this offset is part of the
predicted variance (E[d²] = Var(d) + E[d]²), so the failure probability
above is not understated. For one fixed key, though, it eats into the
margin on one side. A decomposition whose digits have mean zero would
remove it.

## What the tests check

The operation tests (`gate_bootstrap_test.cpp`, `key_switch_test.cpp`,
`cmux_test.cpp`, ...) check each result against two limits: the
worst-case bound of `NoisePolicy<Op>`
([`noise.hpp`](https://github.com/rysolis/torqus/blob/main/include/tfhe/utility/analysis/noise.hpp)),
and a single-sample 99% threshold derived from the predicted variance.
That threshold, `confidence_threshold`
([`tracker_if.hpp`](https://github.com/rysolis/torqus/blob/main/include/tfhe/utility/analysis/tracker_if.hpp)),
applies the sub-Gaussian tail bound P(|X| > t) ≤ 2·exp(−t²/(2σ²)) with
a union bound over the coefficients. It follows from Assumption 3.11
without assuming exact normality. `gaussian_amplitude_for_max_of` prints
the corresponding Gaussian estimate, for comparison only.

These checks catch a broken operation or formula. They do not judge
whether a parameter set is good enough; use the failure probability
above for that.

## Limitations

- The variance formulas are upper bounds under the Independence
  Heuristic, not exact predictions.
- The failure probability treats the phase error as exactly Gaussian.
- The noise of public-key encryption (a sum of several encryptions of
  zero) is not covered.
- The key-dependent offset above is not modelled per key.
