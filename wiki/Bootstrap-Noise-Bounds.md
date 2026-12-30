# Bootstrap Noise Bounds

[日本語版](Bootstrap-Noise-Bounds-ja)

How torqus predicts the noise of a circuit of bootstrapped gates, turns
it into a decryption failure probability, and checks the prediction
against measurements. [Noise Histograms](Noise-Histograms) shows the
latest measurements on main.

The formulas are the average-case results of Chillotti et al., "TFHE:
Fast Fully Homomorphic Encryption over the Torus"
([eprint 2018/421](https://eprint.iacr.org/2018/421)), with k=1. The
numbers are for the README's parameter set (about 132 bits of security;
see the README's "Parameters and noise"):

| Lwe n | Lwe alpha | Rlwe N | Rlwe alpha | Bg | l | KeySwitch K | t |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 750 | 2⁻¹⁶ | 1024 | 2⁻²³ | 32 | 4 | 8 | 4 |

## Where a gate can fail

Bits are encoded as 0 and 1/4. A gate adds a linear combination of its
two inputs and a constant, rounds the sum to a multiple of 1/(2N) (the
modulus switch), and blind-rotates by it. It decrypts correctly while
that phase stays within the gate's **margin**, so what decides failure is
the variance at the **next bootstrap's input**:

```
Var_in = c1² · Var(input 1) + c2² · Var(input 2) + Var_modswitch
```

| Gate | Linear part | c1², c2² | Margin |
| --- | --- | --- | --- |
| AND / OR / AND-NOT | c1 ± c2 ± 1/8 | 1, 1 | 1/8 |
| XOR | 2 · (c1 + c2) | 4, 4 | 1/4 |

Bootstrapping discards its input's noise, so from the second layer of a
circuit on, every input is an earlier gate's output (after
`GateBootstrap` and `KeySwitch`) with the same variance at any depth.
This steady state decides the failure rate of the whole circuit; fresh
encryptions (variance 2⁻³²) are far below it.

## Variance of each step

`VarianceNoisePolicy<Op>`
([`variance_noise.hpp`](https://github.com/rysolis/torqus/blob/main/include/torqus/utility/analysis/variance_noise.hpp))
implements one formula per operation: `compute` takes the variances of the
operation's noisy inputs (ciphertexts, or the key for `BlindRotate`,
`GateBootstrap` and `KeySwitch`) and returns the output's.

| Step | Variance added | Source |
| --- | --- | --- |
| GateBootstrap (= BlindRotate) | n · (2·l·N·β²·Var(BK) + (1+N)·ε²) | Thm 4.3 / 6.2, Lemma 3.16 |
| KeySwitch | N·t·(K/2)²·Var(KSK) + N·ε_KS² | Thm 4.1 |
| Modulus switch to Z/2N | (n+1) · (1/(4N))² | Section 6.1 |

Var(BK) = (Rlwe alpha)², Var(KSK) = (Lwe alpha)², β = Bg/2,
ε = 1/(2·Bg^l) and ε_KS = 1/(2·K^t). Three differences from the paper:

- **KeySwitch base.** The paper decomposes in binary; torqus takes any
  base K with balanced digits in [-K/2, K/2). Binary is K=2.
- **Digit variance.** As in the paper, a digit's variance is bounded by
  its squared magnitude bound (β², (K/2)²) and a rounding error's by ε².
  A uniform digit actually has about B²/12 and a uniform rounding error
  ε²/3, so the predictions are upper bounds.
- **KeySwitch to a narrower Torus.** When the destination Torus has fewer
  bits q than the source, `mod_switch` rounds `b()` and each `a()[i]` to
  2^-q, and the KeySwitch row gains (N+1)·(2^-(q+1))². The gates switch
  between Tori of the same width, so this term is 0 for them.

For this set:

| Term | Variance | σ |
| --- | --- | --- |
| GateBootstrap, key noise | 2^-15.4 | 4.7×10⁻³ |
| GateBootstrap, rounding | 2^-22.4 | 4.2×10⁻⁴ |
| KeySwitch, key noise | 2^-16.0 | 3.9×10⁻³ |
| KeySwitch, rounding (t=4) | 2^-16.0 | 3.9×10⁻³ |
| **Gate output** | **2^-14.2** | **7.3×10⁻³** |
| Modulus switch | 2^-14.4 | 6.7×10⁻³ |

The bootstrap key's noise is the largest term, at about 42% of the gate
output variance; the key switch's key noise and rounding are about 29%
each. An extra digit (l + 1 or t + 1) divides that step's rounding by
Bg² or K² and raises its key noise in proportion to the digit count.

## From variance to failure probability

Under the paper's Independence Heuristic (Assumption 3.11) the phase
error is treated as Gaussian, and a gate fails when it reaches the
margin:

```
log2 p_fail = log2 erfc(margin / (σ_in · √2))
```

| Gate | σ at next bootstrap input | log2 p_fail |
| --- | --- | --- |
| AND / OR / AND-NOT | 1.228×10⁻² (2^-12.7) | -78.4 |
| XOR | 2.166×10⁻² (2^-11.1) | -100.0 |

Compare these with the failure rate your application tolerates (for
example 2⁻⁶⁴ or 2⁻¹²⁸).

| Function | Gives |
| --- | --- |
| `steady_state_gate_log2_failure_probability<Gate, Kst>()` | the circuit-wide rate, from the parameter sets |
| `gate_log2_failure_probability<Gate>(var1, var2)` | the rate for given input variances |
| `gate_output_variance<Lwe, Rlwe, Decomp, Kst>()` | the gate output variance |
| `modswitch_variance<Lwe, Rlwe>()` | the modulus-switch term |
| `log2_failure_probability(variance, margin)` | the formula above, using erfc's asymptotic expansion where erfc underflows |

## Measured noise

`noise-histogram` (built with `-DTORQUS_BUILD_TOOLS=ON`) runs four
layers of gates, AND, OR, AND-NOT, XOR, each gate taking two outputs of
the layer before (fresh encryptions for the first), and records every
gate output's error. `plot_noise_histogram.py` draws them as one
histogram with the predicted Gaussian overlaid.

```sh
<build-dir>/tools/noise-histogram <samples> out.csv [seed]
python3 tools/noise_histogram/plot_noise_histogram.py out.csv [out.png]
```

Each sample is one bootstrap (about 9 s of CPU on the development
machine; the tool uses all cores). The parameter set is fixed at the top
of
[`noise_histogram.cpp`](https://github.com/rysolis/torqus/blob/main/tools/noise_histogram/noise_histogram.cpp).
The [Noise Histogram workflow](https://github.com/rysolis/torqus/actions/workflows/noise-histogram.yml)
runs it with 400 samples when a change that can affect the noise lands
on main, and fails if an output decrypts to the wrong bit or the mean
square error exceeds the predicted variance.

### Reading the histogram

Every gate kind uses the same test vector, so all outputs share one
distribution. The bars (area normalized to 1) should form one peak
inside the curve, and normally narrower, since the prediction is an
upper bound. Bars wider than the curve mean the prediction underestimates
the noise, and the failure probability cannot be trusted. Two peaks or a cluster of
outliers point to a broken operation. A peak slightly off zero is
expected (see [Key-dependent offset](#key-dependent-offset)).

The failure probability itself cannot be measured: a few hundred samples
cannot observe 2⁻⁶⁰. The histogram checks that the output variance it is
built on is not optimistic. [Noise Histograms](Noise-Histograms) also
lists the failure probability recomputed from the measured variance, and
the number of outputs that actually decrypted wrongly.

### Key-dependent offset

The mean error changes with the key (400 gate outputs per seed, ± one
standard error):

| Seed (key) | Gate output mean |
| --- | --- |
| 0 | +0.79×10⁻³ ± 0.19×10⁻³ |
| 1 | +0.06×10⁻³ ± 0.19×10⁻³ |
| 2 | -0.01×10⁻³ ± 0.18×10⁻³ |

Balanced digits in [-K/2, K/2) have mean -1/2 (for K=8 they are
-4, ..., 3). The key-switch key's errors e_ij are fixed when the key is
generated, so Σ d_ij · e_ij has mean -½ · Σ e_ij, a constant for that
key, of typical size ½ · √(N·t) · Lwe alpha ≈ 4.9×10⁻⁴. Over random keys
the offset is part of the predicted variance (E[d²] = Var(d) + E[d]²),
so the failure probability is not understated, but for one fixed key it
eats into the margin on one side. Digits with mean zero would remove it.

## What the tests check

The operation tests (`gate_bootstrap_test.cpp`, `key_switch_test.cpp`,
`cmux_test.cpp`, ...) check each result against the worst-case bound of
`NoisePolicy<Op>`
([`noise.hpp`](https://github.com/rysolis/torqus/blob/main/include/torqus/utility/analysis/noise.hpp))
and a single-sample 99% threshold from the predicted variance,
`confidence_threshold`
([`test/support/tracking.hpp`](https://github.com/rysolis/torqus/blob/main/test/support/tracking.hpp)):
the sub-Gaussian tail bound P(|X| > t) ≤ 2·exp(-t²/(2σ²)) with a union
bound over the coefficients. They catch a broken operation or formula,
not a parameter set that is too weak.

A ciphertext encrypted under a `PublicKey` of `PkSamples` samples carries
an error of variance (PkSamples / 2)·α², `public_key_encryption_variance`
([`variance_noise.hpp`](https://github.com/rysolis/torqus/blob/main/include/torqus/utility/analysis/variance_noise.hpp)).
`GateFailureProbabilityTest.ReportsPublicKeyInputsAtProductionParams` puts
a gate on two of them, with `min_public_key_samples` samples and the
README's parameter set, at about 2⁻²²⁸ (AND) and 2⁻⁶⁷⁴ (XOR).
