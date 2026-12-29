# torqus proofs

This directory holds Lean 4 proofs, on top of Mathlib, about the algorithms
torqus's headers implement. Each C++ routine is restated as a Lean
definition, and theorems state what it computes. `TorqusProofs/Examples.lean`
checks the definitions on small cases by evaluation. The proofs are built on
their own and do not affect the C++ build; CI builds them in
[`lean.yml`](../../.github/workflows/lean.yml) when `proofs/lean/` changes.

- [What is proved](#what-is-proved)
- [Reviewing a proof](#reviewing-a-proof)
- [What the proofs assume](#what-the-proofs-assume)
- [Building](#building)
- [Writing proofs](#writing-proofs)

## What is proved

Each box is a group of results about one C++ routine, with the Lean file
that holds them. The files are grouped by layer, one directory each:
`Algebra/` for polynomials, `Leveled/` for the operations without the
bootstrap key, `Bootstrap/` for the bootstrap key and what it runs,
`Gate/` for the gates and `Variance/` for the variance analysis. An arrow
from one box to another means the second's proofs use the first. Every box
is proved.

```mermaid
flowchart LR
  subgraph Algebra
    negacyclic["R[X] / (X^N + 1)<br/>Negacyclic.lean"]
    schoolbook["SchoolbookPolyMul<br/>Schoolbook.lean"]
    rotate["rotate<br/>Rotate.lean"]
    contract["PolyMul contract<br/>PolyMul.lean"]
  end
  subgraph Leveled
    gadget["GadgetRepr and KeySwitch digits<br/>Gadget.lean"]
    modswitch["mod_switch<br/>ModSwitch.lean"]
    phase["decrypt, Add, Sub, rotate of a ciphertext<br/>Phase.lean"]
    extract["SampleExtract<br/>SampleExtract.lean"]
    trgsw["trgsw::encrypt and public_encrypt<br/>Trgsw.lean"]
    ks["key_switch_key::generate and KeySwitch<br/>KeySwitch.lean"]
  end
  subgraph Bootstrap
    bk["bootstrap_key::generate<br/>BootstrapKey.lean"]
    ep["ExternalProduct<br/>ExternalProduct.lean"]
    epbound["ExternalProduct error bound<br/>ExternalProductBound.lean"]
    cmux["CMux<br/>CMux.lean"]
    br["BlindRotate<br/>BlindRotate.lean"]
    gb["GateBootstrap<br/>GateBootstrap.lean"]
  end
  subgraph Gate
    dial["Dial&lt;4&gt;<br/>Dial.lean"]
    gates["HomAnd, HomOr, HomAndNot, HomXor<br/>Gates.lean"]
  end
  subgraph Variance
    prob["Random ciphertexts<br/>Probability.lean"]
    variance["ExternalProduct, CMux, BlindRotate, Add, Sub variance<br/>Bootstrap.lean"]
    gatevar["Gate output and input variance<br/>Gate.lean"]
    policy["VarianceNoisePolicy<br/>Policy.lean"]
    sound["VarianceNoisePolicy bounds the errors<br/>Soundness.lean"]
  end

  negacyclic --> schoolbook
  negacyclic --> rotate
  schoolbook --> contract
  schoolbook --> phase
  rotate --> phase
  phase --> extract
  phase --> trgsw
  gadget --> ks
  modswitch --> ks
  trgsw --> ks
  trgsw --> bk
  gadget --> ep
  contract --> ep
  trgsw --> ep
  ep --> epbound
  epbound --> cmux
  cmux --> br
  br --> gb
  modswitch --> gb
  extract --> gb
  phase --> dial
  gb --> gates
  ks --> gates
  dial --> gates
  phase --> prob
  br --> variance
  prob --> variance
  variance --> gatevar
  gates --> gatevar
  gatevar --> policy
  policy --> sound

  classDef proved fill:#dcefdc,stroke:#2e7d32,color:#1b1b1b
  class negacyclic,schoolbook,rotate,contract,gadget,modswitch,phase,extract,trgsw,ks,bk,ep,epbound,cmux,br,gb,dial,gates,prob,variance,gatevar,policy,sound proved
```

The proved results, with the C++ each model mirrors:

| Lean file | C++ | Results |
| --- | --- | --- |
| [`Algebra/Negacyclic.lean`](TorqusProofs/Algebra/Negacyclic.lean) | none | No results: `toPoly` and `negacyclicIdeal`, the ring `R[X] / (X^N + 1)` the other results are stated in |
| [`Algebra/Schoolbook.lean`](TorqusProofs/Algebra/Schoolbook.lean) | [`schoolbook_poly_mul.hpp`](../../include/torqus/algebra/detail/schoolbook_poly_mul.hpp), [`poly.hpp`](../../include/torqus/algebra/poly.hpp) | `schoolbookAddAssign_spec`, `schoolbookSubAssign_spec`: `out ± a * b` in `R[X] / (X^N + 1)` |
| [`Algebra/Rotate.lean`](TorqusProofs/Algebra/Rotate.lean) | [`rotate.hpp`](../../include/torqus/algebra/rotate.hpp) | `rotate_spec`: `X^m * p` in `R[X] / (X^N + 1)` |
| [`Leveled/Gadget.lean`](TorqusProofs/Leveled/Gadget.lean) | [`gadget_repr.hpp`](../../include/torqus/structure/gadget/gadget_repr.hpp), [`key_switch.hpp`](../../include/torqus/operation/leveled/key_switch.hpp) | `GadgetParams word q B b l`: `B = 2^b`, `b ≥ 1`, `b * l ≤ q ≤ word`, which the results take as one hypothesis. `gadgetDigit_mem`, `keySwitchDigit_mem`: each digit is in `[-B/2, B/2)`; `gadgetDigit_reconstruct`, `keySwitchDigit_reconstruct`: the weighted digits give the input up to `1 / (2 * B^l)` |
| [`Leveled/Phase.lean`](TorqusProofs/Leveled/Phase.lean) | [`tlwe_cryptor.hpp`](../../include/torqus/cryptor/detail/tlwe_cryptor.hpp), [`trlwe_cryptor.hpp`](../../include/torqus/cryptor/detail/trlwe_cryptor.hpp), [`add.hpp`](../../include/torqus/operation/leveled/add.hpp), [`sub.hpp`](../../include/torqus/operation/leveled/sub.hpp) | `HasError s c m e`: the phase of `c` is `m + e`. `tlweDecrypt_eq`, `trlweDecrypt_spec`: decrypt returns the phase; `tlwePhase_add`, `tlwePhase_sub`, `trlwePhase_add`, `trlwePhase_sub`: Add and Sub add and subtract phases; `trlwePhase_rotate`: rotating a TRLWE multiplies its phase by `X^m` |
| [`Leveled/SampleExtract.lean`](TorqusProofs/Leveled/SampleExtract.lean) | [`sample_extract.hpp`](../../include/torqus/operation/leveled/sample_extract.hpp) | `tlwePhase_sampleExtract`: the extracted TLWE's phase is coefficient `p` of the TRLWE's phase |
| [`Leveled/ModSwitch.lean`](TorqusProofs/Leveled/ModSwitch.lean) | [`modswitch.hpp`](../../include/torqus/math/modswitch.hpp), [`gate_bootstrap.hpp`](../../include/torqus/operation/bootstrap/gate_bootstrap.hpp), [`torus.hpp`](../../include/torqus/primitive/torus.hpp) | `modSwitchTorus_widen`, `modSwitchTorusTorus_widen`: widening is exact; `modSwitchTorus_round`, `modSwitchTorusTorus_round`: narrowing is off by at most half a step |
| [`Leveled/Trgsw.lean`](TorqusProofs/Leveled/Trgsw.lean) | [`trgsw_cryptor.hpp`](../../include/torqus/cryptor/detail/trgsw_cryptor.hpp), [`trlwe_cryptor.hpp`](../../include/torqus/cryptor/detail/trlwe_cryptor.hpp), [`trgsw.hpp`](../../include/torqus/structure/ciphertext/trgsw.hpp), [`gadget_matrix.hpp`](../../include/torqus/structure/gadget/gadget_matrix.hpp) | `gadgetEntry_eq`: `gadget::entry<Torus, B>(j)` is `1 / B^(j + 1)`, so `ct += mu * gadget::matrix<B>` adds `μ / B^(j + 1)` to rows `j` and `l + j`; `trlwePhase_trgswEncrypt_rowA`, `trlwePhase_trgswEncrypt_rowB`: row `j`'s phase is its noise minus `μ / B^(j + 1)` times the secret, row `l + j`'s its noise plus `μ / B^(j + 1)`; `trlwePhase_trgswPublicEncrypt_rowA`, `trlwePhase_trgswPublicEncrypt_rowB`: the same with the picked samples' phases for the noise. `IsTrgsw b s μm E bk`: `bk`'s rows have these phases with integer noise `E`, the form the results below take a TRGSW in; `trgswEncrypt_isTrgsw`: `trgsw::encrypt` gives one |
| [`Bootstrap/BootstrapKey.lean`](TorqusProofs/Bootstrap/BootstrapKey.lean) | [`bootstrap_key.hpp`](../../include/torqus/structure/key/bootstrap_key.hpp) | `bootstrapKeyGenerate_eq`: TRGSW `i` of the bootstrap key is `trgswEncrypt` of the LWE secret's coefficient `i`, so its rows' phases are those `Leveled/Trgsw.lean` gives; `bootstrapKeyGenerate_isTrgsw`: with integer noise, TRGSW `i` is an `IsTrgsw` of `z i`, as `trlwePhase_blindRotate` and `tlwePhase_gateBootstrap` take |
| [`Algebra/PolyMul.lean`](TorqusProofs/Algebra/PolyMul.lean) | [`poly_mul.hpp`](../../include/torqus/algebra/poly_mul.hpp) | The contract `PolyMul.Sums`: summing products through `forward`, `multiply` and `inverse` gives the sum of their products in `R[X] / (X^N + 1)`. `schoolbookPolyMul_sums`: `SchoolbookPolyMul` meets it for any number of products |
| [`Bootstrap/ExternalProduct.lean`](TorqusProofs/Bootstrap/ExternalProduct.lean) | [`external_product.hpp`](../../include/torqus/operation/bootstrap/primitives/external_product.hpp), [`gadget_repr.hpp`](../../include/torqus/structure/gadget/gadget_repr.hpp) | For any `PolyMul` that meets the contract: `trlwePhase_externalProduct`: the product's phase is the sum of the rows' phases weighted by the TRLWE's digits; `trlwePhase_externalProduct_trgsw`: with a TRGSW of `μ`, it is `μ` times the TRLWE's phase, plus the rows' noise weighted by the digits, plus `μ` times the decomposition's rounding error, at most `1 / (2 * B^l)` in each coefficient |
| [`Bootstrap/ExternalProductBound.lean`](TorqusProofs/Bootstrap/ExternalProductBound.lean) | (as `Bootstrap/ExternalProduct.lean`) | `trlwePhase_externalProduct_bound`: with a TRGSW of `μ` whose rows' noise is at most `β` and a secret with coefficients in `[-1, 1]`, the product's phase is `μ` times the TRLWE's phase plus an error of at most `2 * l * N * (B / 2) * β + μ * (1 + N) * ε` in each coefficient, `ε = 2^(q - b * l) / 2` |
| [`Bootstrap/CMux.lean`](TorqusProofs/Bootstrap/CMux.lean) | [`cmux.hpp`](../../include/torqus/operation/bootstrap/primitives/cmux.hpp) | `trlwePhase_cmux`: with a TRGSW of `μ`, `0` or `1`, as in `trlwePhase_externalProduct_bound`, the output's phase is the phase of `cand0` if `μ = 0` and of `cand1` if `μ = 1`, plus an error of at most `2 * l * N * (B / 2) * β + μ * (1 + N) * ε` in each coefficient |
| [`Bootstrap/BlindRotate.lean`](TorqusProofs/Bootstrap/BlindRotate.lean) | [`blindrotate.hpp`](../../include/torqus/operation/bootstrap/blindrotate.hpp) | `trlwePhase_blindRotate`: with `bk i` a TRGSW of the LWE secret's coefficient `z i`, `0` or `1`, as in `trlwePhase_cmux`, the output's phase is `X^(-b + ∑ i, a_i * z i)` times the phase of `tv`, plus an error of at most `n * 2 * l * N * (B / 2) * β + (∑ i, z i) * (1 + N) * ε` in each coefficient |
| [`Bootstrap/GateBootstrap.lean`](TorqusProofs/Bootstrap/GateBootstrap.lean) | [`gate_bootstrap.hpp`](../../include/torqus/operation/bootstrap/gate_bootstrap.hpp), [`testvector.hpp`](../../include/torqus/utility/testvector.hpp) | `tlwePhase_gateBootstrap`: with `bk` as in `trlwePhase_blindRotate` and the test vector `testvector::generate(c)`, the input's phase rounded to a multiple of `1 / (2N)` is the phase up to `(1 + ∑ i, z i) / (4N)`; the output's phase is `mu / 2 + c` if the rounded phase is in `[1/4, 3/4)` and `mu / 2 - c` otherwise, plus `BlindRotate`'s error |
| [`Leveled/KeySwitch.lean`](TorqusProofs/Leveled/KeySwitch.lean) | [`tlwe_cryptor.hpp`](../../include/torqus/cryptor/detail/tlwe_cryptor.hpp), [`tlwe.hpp`](../../include/torqus/structure/ciphertext/tlwe.hpp), [`key_switch_key.hpp`](../../include/torqus/structure/key/key_switch_key.hpp), [`key_switch.hpp`](../../include/torqus/operation/leveled/key_switch.hpp) | `tlwePhase_tlweEncrypt`: `tlwe::encrypt` of `m` has phase `m` plus its noise; `tlwePhase_keySwitchKeyGenerate`: entry `[i][j]` of the key has phase `z i / K^(j + 1)` plus its noise; `tlwePhase_keySwitch`: with the entries' noise at most `β`, `KeySwitch`'s output has phase `b' - ∑ i, z i * a'_i`, the source's `b` and `a` switched to the destination Torus, plus an error of at most `m * t * (K / 2) * β + (∑ i, z i) * ε`, `ε = 2^(q - b * t) / 2`; `tlwePhase_keySwitch_widen`, `tlwePhase_keySwitch_round`: that is the source's phase, exactly when `mod_switch` widens and rounded to `2^-q` steps, to within `(1 + ∑ i, z i) / 2^(q + 1)`, when it narrows |
| [`Gate/Dial.lean`](TorqusProofs/Gate/Dial.lean) | [`cipher.hpp`](../../include/torqus/cipher/cipher.hpp), [`dial.hpp`](../../include/torqus/cipher/dial.hpp) | `dialIndex_tlweDecrypt`: a TLWE of phase `x / 4 + err` with `\|err\| < 1/8` reads as `x` through `Dial<4>`, so a gate's output reads as its bit while `gateErr < 1/8` |
| [`Gate/Gates.lean`](TorqusProofs/Gate/Gates.lean) | [`hom_and.hpp`](../../include/torqus/gate/hom_and.hpp), [`hom_or.hpp`](../../include/torqus/gate/hom_or.hpp), [`hom_and_not.hpp`](../../include/torqus/gate/hom_and_not.hpp), [`hom_xor.hpp`](../../include/torqus/gate/hom_xor.hpp) | `tlwePhase_homAnd`, `tlwePhase_homOr`, `tlwePhase_homAndNot`, `tlwePhase_homXor`: with the bootstrap and key-switching keys of `GateKeys` and inputs of phase `x1 / 4 + e1` and `x2 / 4 + e2`, if the inputs' errors and the rounding to multiples of `1 / (2N)` stay within the margin, each gate's `exec` (combine, `GateBootstrap`, `key_switch`) outputs phase `(x1 && x2) / 4`, `(x1 \|\| x2) / 4`, `(x1 && !x2) / 4` or `(x1 ^^ x2) / 4` plus an error of at most `gateErr`, `BlindRotate`'s bound plus `KeySwitch`'s |

For the variance analysis ([#104](https://github.com/rysolis/torqus/issues/104)
step 11), each error above is also written out as an expression: the keys'
noise weighted by the digits, and each rounding error as the integer
`ZMod.valMinAbs` gives. These definitions are not C++ code; review them
with the results that use them.

| Lean file | The error, written out | Results |
| --- | --- | --- |
| [`Leveled/Gadget.lean`](TorqusProofs/Leveled/Gadget.lean) | `gadgetDigitRound`, `keySwitchDigitRound`: the digits' rounding error at `v` | `_spec`: the weighted digits are `v` plus it; `_abs`: twice it is at most `2^(q - b * l)` |
| [`Leveled/ModSwitch.lean`](TorqusProofs/Leveled/ModSwitch.lean) | `modSwitchTorusRound`, `modSwitchTorusTorusRound`: `mod_switch`'s rounding error at `v` | `_spec` and, when it narrows, `_abs`, as above |
| [`Bootstrap/ExternalProductBound.lean`](TorqusProofs/Bootstrap/ExternalProductBound.lean) | `extProdNoise`: the rows' noise weighted by the digits; `extProdRound`: `ε_b - s * ε_a` from `gadgetDigitRound` | `trlwePhase_externalProduct_err`: the error is `extProdNoise + μ * extProdRound`; `abs_extProdNoise_le`, `abs_extProdRound_le` bound each part |
| [`Bootstrap/CMux.lean`](TorqusProofs/Bootstrap/CMux.lean) | (the external product's, on `cand1 - cand0`) | `trlwePhase_cmux_err` |
| [`Bootstrap/BlindRotate.lean`](TorqusProofs/Bootstrap/BlindRotate.lean) | `blindRotateErr`: round by round, the error so far rotated by `a_i * z i` plus the round's `extProdNoise + z i * extProdRound` | `trlwePhase_blindRotate_err`; `abs_blindRotateErr_le` |
| [`Bootstrap/GateBootstrap.lean`](TorqusProofs/Bootstrap/GateBootstrap.lean) | `gateBootstrapRound`: `mod_switch<2N>`'s rounding of the input's phase; `gateBootstrapErr`: coefficient `0` of `blindRotateErr` | `tlwePhase_gateBootstrap_err`; `abs_gateBootstrapRound_le` |
| [`Leveled/KeySwitch.lean`](TorqusProofs/Leveled/KeySwitch.lean) | `keySwitchNoise`: the key's noise weighted by the digits; `keySwitchRound`: from `keySwitchDigitRound`; `keySwitchModRound`: `mod_switch`'s rounding of the source's phase | `tlwePhase_keySwitch_err`, `tlwePhase_keySwitch_widen_err`, `keySwitch_modRound`; `abs_keySwitchNoise_le`, `abs_keySwitchRound_le`, `abs_keySwitchModRound_le` |
| [`Gate/Gates.lean`](TorqusProofs/Gate/Gates.lean) | `GateKeysWith`: `GateKeys` with the noise given; `gateTailErr`: `gateBootstrapErr` plus `keySwitchNoise` and `keySwitchRound` | `tlwePhase_homAnd_err`, `_homOr_err`, `_homAndNot_err`, `_homXor_err`: if the input's actual error plus `gateBootstrapRound` is within the margin, the output's error is `gateTailErr`; `abs_gateTailErr_le`: `\|gateTailErr\| ≤ gateErr` |

The bounded results in the table above follow from these.

The variance results a review reads are in
[`Variance/Soundness.lean`](TorqusProofs/Variance/Soundness.lean), one theorem
per operation. Each says that, under the hypotheses below, the output's phase
is its message plus an error, and that each coefficient of that error, as a
fraction of the Torus, has second moment at most what `VarianceNoisePolicy`
([`variance_noise.hpp`](../../include/torqus/utility/analysis/variance_noise.hpp))
computes. The first half proves that the error named is the output's error,
and the bound is the model of the C++ function, so neither needs checking by
hand: what is left to review is the hypotheses and the C++ models in
`Variance/Policy.lean`. `μ[f]` is the expectation of `f`, `ω` an outcome of the
random keys, and `μm` the message of a TRGSW (`μ` is the measure).

| Hypothesis | Says |
| --- | --- |
| `GadgetParams word q B b l` (`Leveled/Gadget.lean`) | `B = 2^b`, `b ≥ 1`, `b * l ≤ q ≤ word` |
| `HasError s c m e` (`Leveled/Phase.lean`) | the phase of `c` under `s` is `m + e` |
| `IsTrgsw b s μm E bk` (`Leveled/Trgsw.lean`) | `bk` is a TRGSW of `μm` under `s` with rows' noise `E`, as `trgsw::encrypt` makes |
| `KeyNoise μ q E V` | each coefficient of `E` has mean 0, any two are uncorrelated, and each has `μ[(E / 2^q)^2] ≤ V` |
| `SecondMomentLe μ q X v` | `μ[(X / 2^q)^2] ≤ v`, with `X` square integrable (Lean's integral of a function that is not is 0, so without it the bound would say nothing) |
| `Uncorrelated μ X Y` | `μ[X * Y] = 0` |
| `IndependenceHeuristic μ ρ X` | the rounding errors `ρ` are pairwise uncorrelated and each uncorrelated with `X` (Chillotti et al., Assumption 3.11) |
| `A ⟂ᵢ[μ] E` | `A` and `E` are independent |

With `σ²` the second moment of each coefficient of the output's error, as a
fraction of the Torus, `V` and `V'` the bounds of the bootstrap key's and the
key-switching key's noise, and `ϑ(V) = 2 l N (B / 2)^2 V + (1 + N) ε^2`,
`ε = 2^-(b l + 1)` (`cmux_vartheta`):

| Theorem | Output | `σ²` at most | C++ | Chillotti et al. |
| --- | --- | --- | --- | --- |
| `add_variance`, `sub_variance` | message `m1 ± m2`, error `e1 ± e2` | `v1 + v2` | `VarianceNoisePolicy<Add>`, `<Sub>` | none |
| `externalProduct_variance` | message `μm * m`, error `externalProductErr` | `v + ϑ(V)` | `VarianceNoisePolicy<ExternalProduct>` | Corollary 3.14 |
| `cmux_variance` | the message `μm` selects, error `cmuxErr` | `max(v0, v1) + ϑ(V)` | `VarianceNoisePolicy<CMux>` | Lemma 3.16 |
| `blindRotate_variance` | message `X^((2N - b) % 2N + ∑ a_i z_i)` times `tv`'s phase, error `blindRotateErr` | `n ϑ(V)` | `VarianceNoisePolicy<BlindRotate>::from_key_variance` | Theorem 4.3 |
| `gateOutput_variance` | the gate's error `gateTailErr` | `n ϑ(V) + N t (K / 2)^2 V' + N ε'^2`, `ε' = 2^-(kb t + 1)` | `gate_output_variance` | Theorems 6.2 and 4.1 |
| `gateInput_variance` | the error `GateBootstrap` rotates by | `a1^2 v1 + a2^2 v2 + (n + 1) (1 / (4N))^2` | `gate_bootstrap_input_variance` | Section 6.1, Algorithm 9 |

Reading a gate's failure probability off a Gaussian, as
`gate_log2_failure_probability` does, is not proved.

The files below hold the steps of these, which a review need not read.

[`Variance/Bootstrap.lean`](TorqusProofs/Variance/Bootstrap.lean) and
[`Variance/Gate.lean`](TorqusProofs/Variance/Gate.lean) take the keys' noise as random
variables (Mathlib's `ProbabilityTheory`) and bound the second moment of
these errors by the average-case formulas of
[`variance_noise.hpp`](../../include/torqus/utility/analysis/variance_noise.hpp)
(Chillotti et al., Theorem 4.3 and Theorem 4.1). Errors are integers, in
units of `2^-q`; `V` and `V'` bound the second moment of each coefficient of
the bootstrap key's and the key-switching key's noise.

| Lean file | Mentions | Results |
| --- | --- | --- |
| [`Variance/Probability.lean`](TorqusProofs/Variance/Probability.lean) | The discrete σ-algebra on `Trlwe` and `Tlwe` | No results a review reads: the second moment of a sum of uncorrelated terms, of a product of independent ones, and of a bounded one |
| [`Variance/Bootstrap.lean`](TorqusProofs/Variance/Bootstrap.lean) | `blindRotateDiff`: the TRLWE round `k` decomposes; `trlweDigitRound`: the decomposition's rounding error of each of its coefficients; `roundsBefore`: the TRGSWs and noise of the rounds before `k` | `integral_trlweAddErr_sq_le`, `integral_trlweSubErr_sq_le`: with the inputs' errors uncorrelated, the error of `Add` and `Sub` has second moment at most `v1 + v2`, `VarianceNoisePolicy<Add>` and `<Sub>`; `integral_extProdErr_sq_le`: the external product adds at most `vartheta = 2 * l * N * (B / 2)^2 * V + (1 + N) * ε^2`, `ε = 2^(q - b * l) / 2`, `cmux_vartheta`, to an error `y` so far; `integral_externalProductErr_sq_le`: so `ExternalProduct`'s error is at most `v + vartheta`, `VarianceNoisePolicy<ExternalProduct>`; `integral_cmuxErr_sq_le`: and `CMux`'s at most `max v0 v1 + vartheta`, `VarianceNoisePolicy<CMux>`; `integral_blindRotateErr_sq_le`: by `n` CMuxes, each coefficient of `blindRotateErr` has second moment at most `n * vartheta`, `BlindRotate`'s `n * cmux_vartheta` |
| [`Variance/Gate.lean`](TorqusProofs/Variance/Gate.lean) | `gateTestVector`, `gateAmount`: what `gateTail` blind-rotates; `gateKeySwitchRound`: the key switch's rounding error of each `a()[i]`; `gateInputRound`: `mod_switch<2N>`'s rounding error of each coefficient of the TLWE `GateBootstrap` takes | `integral_gateTailErr_sq_le`: `gateTailErr` has second moment at most `n * vartheta + N * t * (K / 2)^2 * V' + N * ε'^2`, `ε' = 2^(q - kb * t) / 2`, `gate_output_variance`; `integral_gateInput_sq_le`: with inputs' errors `e1`, `e2` of second moment at most `v1`, `v2`, the error `GateBootstrap` rotates by, `a1 * e1 + a2 * e2 + gateBootstrapRound`, has second moment at most `a1^2 * v1 + a2^2 * v2 + (1 + n) * ε^2`, `ε = 2^(q - m) / 2`, `2N = 2^m`, `gate_bootstrap_input_variance` |

[`Variance/Policy.lean`](TorqusProofs/Variance/Policy.lean) models the functions of
[`variance_noise.hpp`](../../include/torqus/utility/analysis/variance_noise.hpp)
that compute these bounds, with `double` taken as `ℝ`. They work in units of
the Torus where the bounds above are in units of `2^-q`, so each equals its
bound over `(2^q)^2` when its key and input variances are `V / (2^q)^2`,
`V' / (2^q)^2`, `v1 / (2^q)^2` and `v2 / (2^q)^2`.

| Lean file | Models | Results |
| --- | --- | --- |
| [`Variance/Policy.lean`](TorqusProofs/Variance/Policy.lean) | `gadgetEps`, `cmuxVartheta`: `variance_noise_detail`'s `gadget_eps` and `cmux_vartheta`; `addVariance`: `VarianceNoisePolicy<Add>::compute` and `<Sub>`'s; `externalProductVariance`, `cmuxVariance`: `VarianceNoisePolicy<ExternalProduct>::compute` and `<CMux>`'s; `blindRotateVariance`: `VarianceNoisePolicy<BlindRotate>::from_key_variance`; `keySwitchEps`, `keySwitchModSwitchVariance`, `keySwitchVariance`: `VarianceNoisePolicy<KeySwitch>`'s `eps`, `mod_switch_variance` and `from_key_variance`; `gateOutputVariance`: `gate_output_variance`; `GateKind`: `GateNoiseShape`'s coefficient squares; `gateModswitchVariance`: `modswitch_variance`; `gateBootstrapInputVariance`: `gate_bootstrap_input_variance` | `cmuxVartheta_eq`: `integral_extProdErr_sq_le`'s `vartheta`; `addVariance_eq`: the bound of `integral_trlweAddErr_sq_le` and `integral_trlweSubErr_sq_le`; `externalProductVariance_eq`: `integral_externalProductErr_sq_le`'s; `cmuxVariance_eq`: `integral_cmuxErr_sq_le`'s; `blindRotateVariance_eq`: `integral_blindRotateErr_sq_le`'s; `gateOutputVariance_eq`: `integral_gateTailErr_sq_le`'s, the key switch within one Torus; `gateBootstrapInputVariance_eq`: `integral_gateInput_sq_le`'s |

## Reviewing a proof

Each file is split by banners into what a reviewer reads and what only Lean
needs to check:

- **REVIEW: model of the C++ code**: the Lean definitions of a C++ routine.
  Each docstring quotes the C++ it mirrors; check them line by line against
  it and against the header the banner names.
- **REVIEW: specification**: the mathematical objects the results are stated
  in. Each docstring says what to check.
- **NOT FOR REVIEW: proof steps**: the definitions and lemmas the proofs use.
  Lean checks them; they need not be read.
- **REVIEW: results**: the theorems. Read each statement up to `:= by`; the
  proof after it need not be read.
- **NOT FOR REVIEW: steps of `Variance/Soundness.lean`**: the variance bounds
  in units of `2^-q`, which that file's results are proved from.

A result's statement mentions only definitions under a REVIEW banner, so a
review that checks those definitions and the statements covers everything.

A proof Lean accepts is correct, however hard it is to follow, as long as it
does not use `sorry`. What a review has to settle is whether the model
matches the C++ and whether the statements say what is wanted.

## What the proofs assume

The proofs hold for the Lean models. That they say something about the C++
rests on the following, which Lean does not check. The last column says
what in the C++ makes each one hold: a concept or `requires` clause, a
`static_assert`, an exception, or nothing, in which case it rests on review.

| Assumption | Models | Checked in the C++ by |
| --- | --- | --- |
| Each model matches the C++ it mirrors. | all | nothing: review against the C++ quoted in each model's docstring, and the values in `Examples.lean`, taken from the C++ where it can be called |
| A `ModTorus<QBit, Word>` is `ZMod (2^QBit)`, as every operation masks its result to `QBit` bits. A `BasicUInt<Word>` operand (the schoolbook product's left operand, and the secret key coefficient `tlwe::decrypt` multiplies by) is taken modulo `2^QBit` too: it is a residue modulo `2^w`, `w` the width of `Word` and at least `QBit`, and `BasicUInt * ModTorus` masks the product to `QBit` bits. | those over a ring `R`, in `Algebra/Schoolbook.lean`, `Algebra/Rotate.lean`, `Leveled/Phase.lean`, `Leveled/SampleExtract.lean`, `Leveled/Trgsw.lean`, `Algebra/PolyMul.lean`, `Bootstrap/ExternalProduct.lean`, `Bootstrap/ExternalProductBound.lean`, `Bootstrap/CMux.lean`, `Bootstrap/BootstrapKey.lean`, `Bootstrap/BlindRotate.lean`, `Bootstrap/GateBootstrap.lean`, `Leveled/KeySwitch.lean` and `Gate/Gates.lean` | nothing: review |
| `Vector` and `Poly` add and subtract coefficient by coefficient. The models follow the scalar loop of `simd_ops::add_assign` and `sub_assign` ([`simd_ops.hpp`](../../include/torqus/algebra/detail/simd_ops.hpp)); the NEON lanes used in its place are not proved to compute the same. | `schoolbookAddAssign`, `schoolbookSubAssign`, `trlweDecrypt`, `tlweAdd`, `tlweSub`, `trlweAdd`, `trlweSub`, `trgswAdd` | nothing: review |
| A gadget base is a power of two, at least 2. | `gadgetDigit`, `keySwitchDigit` | concept: `decompose_concept` and `kst_concept` ([`concept/tfhe.hpp`](../../include/torqus/concept/tfhe.hpp)) |
| A gadget's digits fit in the Torus (`Bbit * l <= QBit`). | `gadgetDigit`, `keySwitchDigit`, `gadgetEntry` | `static_assert` in `GadgetRepr`, `KeySwitch`, the TRGSW's `+= mu * gadget::matrix<B>` and `key_switch_key::generate` |
| A `GadgetRepr` or `KeySwitch` digit `d` is the `uint_for_t<Torus>` holding `d mod 2^w` ([`uint.hpp`](../../include/torqus/primitive/uint.hpp)); the model returns `d`. `ExternalProduct` and `KeySwitch` multiply with that `uint_for_t<Torus>`, which the model takes as `d` in `ZMod (2^QBit)`. | `gadgetDigit`, `keySwitchDigit`, `gadgetRepr`, `externalProduct`, `keySwitch` | nothing: review |
| `mod_switch`'s modulus `M` is `2^m`, with `m < 64`. | `modSwitch`, `modSwitchTorus` | `requires` (a power of two); `M` is a `uint64_t` and `ModInt<0>` does not compile, so `m < 64` |
| `mod_switch`'s Torus widths are at most 64, as it computes in `uint64_t`. | `modSwitch`, `modSwitchTorus`, `modSwitchTorusTorus` | `static_assert` in each `mod_switch` |
| A `PolyMul` other than `SchoolbookPolyMul` meets `PolyMul.Sums` for the `2 * l` products of each sum and digits at most `B / 2`, which is what its `can_accumulate` claims. | `externalProduct` | `static_assert` on `can_accumulate` checks the scheme's claim; the claim itself is the scheme's to prove |
| A `TRGSW<Torus, N, l, PolyMul>` holds `PolyMul::forward` of each row of the TRGSW it was made from (`bootstrap_key::prepare`). | `externalProduct` | nothing: review |
| A default `Poly` or `Vector`, and so a default `TRLWE`, `TRGSW` and a default `TLWE`'s `a()`, has every coefficient 0, as `Container` allocates with `make_unique<raw_value_type[]>(Size)`. | `trgswEncrypt`, `trgswPublicEncrypt`, `bootstrapKeyGenerate` (the `Poly<Torus, N>()` each row encrypts), `gateBootstrap` (`offset`'s `a()`), `keySwitch` (`dst`'s `a()`), `gateTail` (`tv`'s `a()`), `homAnd`, `homOr`, `homAndNot` (`offset`'s `a()`) | nothing: review |
| A default `ModTorus`, and so a default `TLWE`'s `b()`, is 0, as `ModTorus` initializes `value_ = 0` ([`torus.hpp`](../../include/torqus/primitive/torus.hpp)). | `tlweEncrypt` (`ct.b()` before the loop) | nothing: review |
| A `ModInt<M>` holds its value below `M`, as its operations reduce it, and `M = 2 * N` fits in `uint32_t`. `blindRotate` takes `amount[i].value()` as is, where the C++ casts it to `uint32_t`, and `(-b).value()` as `(M - b) % M`. | `blindRotateAcc` | nothing: review |
| `ModTorus<q, Word>(raw, resolution)` is `floor(raw * 2^q / resolution) mod 2^q`, as its comment says; its long division is not modeled. | `torusOf`: the gates' `mu` and `1/8`, and `Dial`'s `value_` | nothing: review |
| A gate's `Torus` and `rTorus` are the same `ModTorus<q, Word>`. | `gateTail`, `homAnd`, `homOr`, `homAndNot`, `homXor` | compile error: `GateBootstrap::exec_impl` takes the gate's `mu` as an `rTorus`, and a `ModTorus` of another width does not convert to it |
| A Torus a `Dial` reads is at most 64 bits wide, and `Resolution` is below `2^32`. | `dialIndex`, `nearestTick` | `static_assert` in `Dial::widen`; `Resolution` is a `uint32_t` |
| `SampleExtract`'s `p` is below `N`; the model takes `p` in `Fin N`. | `sampleExtract` | exception: `std::out_of_range` |
| Index arithmetic does not overflow `size_t`: `i + j` in the schoolbook product, `i + 2N - m'` in `rotate` and `N + p - i` in `SampleExtract`, with `N` a ring dimension. | `schoolbookAccumulate`, `rotate`, `sampleExtract` | nothing: review |
| `rotate`'s `uint32_t m` and the model's natural number `m` agree, as only `m % (2N)` is used. | `rotate`, `trlweRotate` | nothing: review |
| Each round's bootstrap-key noise is independent of the rounds before it, the key-switching key's of the bootstrap key's, and each key's noise coefficients have mean 0, are pairwise uncorrelated and have second moment at most `V` (or `V'`). `gaussian_noise` ([`randomize.hpp`](../../include/torqus/algebra/utility/randomize.hpp)) draws each coefficient afresh and rounds it to `2^-q`; `VarianceNoisePolicy` takes `V` as `alpha^2`, leaving out that rounding's at most `2^-2q / 4`. | `externalProduct_variance`, `cmux_variance`, `blindRotate_variance`: `hE` (`KeyNoise`), `hind`; `gateOutput_variance`: `hE`, `hind`, `hE'`, `hind'` | nothing: review; the samples' independence rests on the random engine |
| The Independence Heuristic (Chillotti et al., Assumption 3.11): the rounding errors of each round's gadget decomposition are pairwise uncorrelated and uncorrelated with the error so far, and so are the key switch's with `GateBootstrap`'s error. They are determined by the noise before them, so this is not proved. | `externalProduct_variance`, `cmux_variance`, `blindRotate_variance`: `hH` (`IndependenceHeuristic`); `gateOutput_variance`: `hH`, `hH'` | nothing: a heuristic, as in the paper |
| The two inputs of `Add` and `Sub` have uncorrelated errors. They may be earlier results under the same keys, so this is not proved; `VarianceNoisePolicy<Add>` and `<Sub>` add the variances as if it held. | `add_variance`, `sub_variance`: `h12` | nothing: an assumption on the inputs |
| A gate's two inputs' errors are uncorrelated, and `mod_switch<2N>`'s rounding errors of the gate's sum of them are pairwise uncorrelated and uncorrelated with both inputs' errors. The inputs are earlier gates' outputs, often under the same keys, and the rounding errors are determined by them, so this is not proved; `gate_bootstrap_input_variance` adds the variances as if it held. | `gateInput_variance`: `h12`, `hH1`, `hH2` | nothing: a heuristic, as in the paper |
| `VarianceNoisePolicy`'s `double` arithmetic computes the real numbers it stands for: its rounding is not modeled, `std::ldexp(1.0, -k)` is `2^-k`, and `uint32_t` products such as `N * t` do not wrap. | `gadgetEps`, `cmuxVartheta`, `blindRotateVariance`, `keySwitchEps`, `keySwitchModSwitchVariance`, `keySwitchVariance`, `gateOutputVariance`, `gateModswitchVariance`, `gateBootstrapInputVariance` | nothing: review; `double`'s rounding error is relative, about `2^-53` per operation |
| Lean's kernel and Mathlib are sound, at the versions pinned in [`lean-toolchain`](lean-toolchain) and [`lake-manifest.json`](lake-manifest.json). | all | not a C++ matter |

## Building

Install elan, which installs the Lean version pinned in
[`lean-toolchain`](lean-toolchain) on first use:

```bash
brew install elan-init     # macOS
curl -sSf https://raw.githubusercontent.com/leanprover/elan/master/elan-init.sh | sh   # Linux
```

Then fetch Mathlib's prebuilt files (about 8 GB, under `proofs/lean/.lake/`;
without them Mathlib itself is compiled, which takes hours) and build:

```bash
cd proofs/lean
lake exe cache get
lake build
```

A theorem not yet proved ends in `sorry` and shows up as a `declaration uses
'sorry'` warning. CI builds with `--wfail`, which fails on any warning, so a
`sorry` (or any other warning) does not pass CI. To check the same locally:

```bash
lake build --wfail
```

## Writing proofs

- **Model the C++ as it is written.** Keep its structure, so each Lean
  definition can be compared with the code it mirrors: one definition per
  loop body, the same index arithmetic, the same order of loops, and the
  same operations passed in as parameters (`add_op` and `sub_op`). A
  `ModTorus<QBit>` is `ZMod (2^QBit)`. Bit operations on a word stay bit
  operations (`>>>`, `<<<`, `&&&`) on a natural number, reduced modulo
  `2^w` wherever the C++ can wrap. Lean's `>>>` and `<<<` bind tighter than
  `%`, so write `(x % 2 ^ 64) >>> d`, not `x % 2 ^ 64 >>> d`.
- **Check each model on small cases** in `TorqusProofs/Examples.lean` with
  `decide`, before proving anything about it. Choose a modulus large enough
  that a wrong value is not equal to the right one by accident. Where the
  C++ can be called on the same input, take the expected values from it.
- **Put each declaration under its banner.** State each result in terms of
  REVIEW definitions only; anything else it needs goes under NOT FOR REVIEW,
  `private` unless another file's proofs use it.
- **Leave soundness to the kernel.** Do not declare an `axiom`, and do not use
  `native_decide`, which trusts compiled code instead of the kernel. `#print
  axioms` on a result should list only `propext`, `Classical.choice` and
  `Quot.sound`.
- **Put each file in its layer's directory** (`Algebra/`, `Leveled/`,
  `Bootstrap/`, `Gate/`, `Variance/`), and a lemma more than one file uses
  in the lowest file both import, not a `private` copy in each.
- **Keep this README current.** A PR that proves something adds its box to
  the graph, its row to the table of results,
  and any new assumption to the table of assumptions.
- Follow [Mathlib's style](https://leanprover-community.github.io/contribute/style.html):
  its file header, naming and 100-column lines.
