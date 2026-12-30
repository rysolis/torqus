# torqus proofs

This directory holds Lean 4 proofs, on top of Mathlib, about the algorithms
torqus's headers implement. Each C++ routine is restated as a Lean
definition, and theorems state what it computes. The proofs are built on
their own and do not affect the C++ build; CI builds them in
[`lean.yml`](../../.github/workflows/lean.yml) when `proofs/lean/` changes.

- [What a review reads](#what-a-review-reads)
- [What is proved](#what-is-proved)
- [Error variance](#error-variance)
- [What the proofs assume](#what-the-proofs-assume)
- [Building](#building)
- [Writing proofs](#writing-proofs)

## What a review reads

Lean checks every proof, so a review does not read them. It checks three
things:

1. **The models.** Each Lean definition of a C++ routine quotes the C++ it
   mirrors in its docstring; compare the two line by line.
2. **The statements.** Each theorem's statement, up to `:= by`, says what is
   wanted. The ones that matter most are those in
   [`Variance/Soundness.lean`](TorqusProofs/Variance/Soundness.lean)
   ([Error variance](#error-variance)).
3. **The assumptions** in [What the proofs assume](#what-the-proofs-assume),
   which Lean cannot check.

Banners in each file mark what to read:

- **REVIEW: model of the C++ code**: the Lean definitions of a C++ routine,
  to check against the header the banner names.
- **REVIEW: specification**: the mathematical objects the results are stated
  in. Each docstring says what to check.
- **REVIEW: results**: the theorems.
- **NOT FOR REVIEW: proof steps**, and **NOT FOR REVIEW: steps of
  `Variance/Soundness.lean`**: definitions and lemmas only the proofs use.

A result's statement mentions only definitions under a REVIEW banner, so
checking those definitions and the statements covers everything. A proof
Lean accepts is correct as long as it does not use `sorry`, which CI rejects.

## What is proved

Each box is a Lean file and the C++ routine it is about. An arrow means the
second file's proofs use the first's. Every box is proved.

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
    trgsw["trgsw::encrypt<br/>Trgsw.lean"]
    ks["key_switch_key::generate and KeySwitch<br/>KeySwitch.lean"]
    pk["Encryptor&lt;PublicKey&gt;<br/>PublicKey.lean"]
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
  ks --> pk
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
  pk --> sound

  classDef proved fill:#dcefdc,stroke:#2e7d32,color:#1b1b1b
  class negacyclic,schoolbook,rotate,contract,gadget,modswitch,phase,extract,trgsw,ks,pk,bk,ep,epbound,cmux,br,gb,dial,gates,prob,variance,gatevar,policy,sound proved
```

What each file proves, with its main theorems. `B` and `l` are the gadget's
base and length, `N` the ring dimension, `n` the LWE dimension, `z i` the LWE
secret's coefficients, and an error bound holds in each coefficient.

### Algebra

- [`Negacyclic.lean`](TorqusProofs/Algebra/Negacyclic.lean): the ring
  `R[X] / (X^N + 1)` the other results are stated in (`toPoly`,
  `negacyclicIdeal`). No C++ counterpart.
- [`Schoolbook.lean`](TorqusProofs/Algebra/Schoolbook.lean)
  ([`schoolbook_poly_mul.hpp`](../../include/torqus/algebra/detail/schoolbook_poly_mul.hpp),
  [`poly.hpp`](../../include/torqus/algebra/poly.hpp)): the schoolbook
  product computes `out ± a * b` in that ring (`schoolbookAddAssign_spec`,
  `schoolbookSubAssign_spec`).
- [`Rotate.lean`](TorqusProofs/Algebra/Rotate.lean)
  ([`rotate.hpp`](../../include/torqus/algebra/rotate.hpp)): `rotate` by `m`
  is multiplication by `X^m` (`rotate_spec`).
- [`PolyMul.lean`](TorqusProofs/Algebra/PolyMul.lean)
  ([`poly_mul.hpp`](../../include/torqus/algebra/poly_mul.hpp)): the contract
  `PolyMul.Sums` a `PolyMul` meets: summing products through `forward`,
  `multiply` and `inverse` gives the sum of the products.
  `SchoolbookPolyMul` meets it (`schoolbookPolyMul_sums`).

### Leveled

- [`Gadget.lean`](TorqusProofs/Leveled/Gadget.lean)
  ([`gadget_repr.hpp`](../../include/torqus/structure/gadget/gadget_repr.hpp),
  [`key_switch.hpp`](../../include/torqus/operation/leveled/key_switch.hpp)):
  each digit is in `[-B/2, B/2)` and the weighted digits give the input to
  within `1 / (2 * B^l)` (`gadgetDigit_mem`, `gadgetDigit_reconstruct`, and
  the same for `keySwitchDigit`).
- [`ModSwitch.lean`](TorqusProofs/Leveled/ModSwitch.lean)
  ([`modswitch.hpp`](../../include/torqus/math/modswitch.hpp),
  [`gate_bootstrap.hpp`](../../include/torqus/operation/bootstrap/gate_bootstrap.hpp),
  [`torus.hpp`](../../include/torqus/primitive/torus.hpp)): `mod_switch` is
  exact when it widens and off by at most half a step when it narrows
  (`modSwitchTorus_widen`, `modSwitchTorus_round`).
- [`Phase.lean`](TorqusProofs/Leveled/Phase.lean)
  ([`tlwe_cryptor.hpp`](../../include/torqus/cryptor/detail/tlwe_cryptor.hpp),
  [`trlwe_cryptor.hpp`](../../include/torqus/cryptor/detail/trlwe_cryptor.hpp),
  [`add.hpp`](../../include/torqus/operation/leveled/add.hpp),
  [`sub.hpp`](../../include/torqus/operation/leveled/sub.hpp)): decrypt
  returns the phase, `Add` and `Sub` add and subtract phases, and rotating a
  TRLWE multiplies its phase by `X^m` (`tlweDecrypt_eq`, `tlwePhase_add`,
  `trlwePhase_rotate`, ...). `HasError s c m e` says the phase of `c` is
  `m + e`.
- [`SampleExtract.lean`](TorqusProofs/Leveled/SampleExtract.lean)
  ([`sample_extract.hpp`](../../include/torqus/operation/leveled/sample_extract.hpp)):
  the extracted TLWE's phase is coefficient `p` of the TRLWE's phase
  (`tlwePhase_sampleExtract`).
- [`Trgsw.lean`](TorqusProofs/Leveled/Trgsw.lean)
  ([`trgsw_cryptor.hpp`](../../include/torqus/cryptor/detail/trgsw_cryptor.hpp),
  [`trlwe_cryptor.hpp`](../../include/torqus/cryptor/detail/trlwe_cryptor.hpp),
  [`trgsw.hpp`](../../include/torqus/structure/ciphertext/trgsw.hpp),
  [`gadget_matrix.hpp`](../../include/torqus/structure/gadget/gadget_matrix.hpp)):
  `trgsw::encrypt` of `μ` gives rows whose phases are
  their noise plus `μ / B^(j + 1)` in the right place. `IsTrgsw b s μm E bk`
  names that form, which the later results take a TRGSW in
  (`trgswEncrypt_isTrgsw`).
- [`KeySwitch.lean`](TorqusProofs/Leveled/KeySwitch.lean)
  ([`tlwe_cryptor.hpp`](../../include/torqus/cryptor/detail/tlwe_cryptor.hpp),
  [`tlwe.hpp`](../../include/torqus/structure/ciphertext/tlwe.hpp),
  [`key_switch_key.hpp`](../../include/torqus/structure/key/key_switch_key.hpp),
  [`key_switch.hpp`](../../include/torqus/operation/leveled/key_switch.hpp)):
  `tlwe::encrypt` and the key's entries have the phases they should
  (`tlwePhase_tlweEncrypt`, `tlwePhase_keySwitchKeyGenerate`). With the key's
  noise at most `β`, `KeySwitch`'s output has the source's
  phase, switched to the destination Torus, plus an error of at most
  `m * t * (K / 2) * β + (∑ i, z i) * ε` (`tlwePhase_keySwitch`). The phase
  is exact when `mod_switch` widens and rounded when it narrows
  (`tlwePhase_keySwitch_widen`, `tlwePhase_keySwitch_round`).
- [`PublicKey.lean`](TorqusProofs/Leveled/PublicKey.lean)
  ([`encryptor.hpp`](../../include/torqus/encryptor.hpp)): encrypting `m`
  under a public key gives phase `m` plus each sample's phase times its
  choice, `0` or `1` (`tlwePhase_tlwePublicEncrypt`).

### Bootstrap

- [`BootstrapKey.lean`](TorqusProofs/Bootstrap/BootstrapKey.lean)
  ([`bootstrap_key.hpp`](../../include/torqus/structure/key/bootstrap_key.hpp)):
  TRGSW `i` of the bootstrap key is an `IsTrgsw` of `z i`
  (`bootstrapKeyGenerate_isTrgsw`).
- [`ExternalProduct.lean`](TorqusProofs/Bootstrap/ExternalProduct.lean)
  ([`external_product.hpp`](../../include/torqus/operation/bootstrap/primitives/external_product.hpp),
  [`gadget_repr.hpp`](../../include/torqus/structure/gadget/gadget_repr.hpp)):
  for any `PolyMul` that meets the contract and a TRGSW of `μ`, the
  product's phase is `μ` times the TRLWE's phase, plus the rows' noise
  weighted by the digits, plus `μ` times the decomposition's rounding error
  (`trlwePhase_externalProduct_trgsw`).
- [`ExternalProductBound.lean`](TorqusProofs/Bootstrap/ExternalProductBound.lean):
  with the rows' noise at most `β` and a secret in `[-1, 1]`, that error is
  at most `2 * l * N * (B / 2) * β + μ * (1 + N) * ε`, where
  `ε = 2^(q - b * l) / 2` (`trlwePhase_externalProduct_bound`).
- [`CMux.lean`](TorqusProofs/Bootstrap/CMux.lean)
  ([`cmux.hpp`](../../include/torqus/operation/bootstrap/primitives/cmux.hpp)):
  for `μ` of `0` or `1`, the output's phase is `cand0`'s or `cand1`'s, plus
  the external product's error (`trlwePhase_cmux`).
- [`BlindRotate.lean`](TorqusProofs/Bootstrap/BlindRotate.lean)
  ([`blindrotate.hpp`](../../include/torqus/operation/bootstrap/blindrotate.hpp)):
  the output's phase is `X^(-b + ∑ i, a_i * z i)` times the test vector's
  phase, plus `n` CMuxes' error (`trlwePhase_blindRotate`).
- [`GateBootstrap.lean`](TorqusProofs/Bootstrap/GateBootstrap.lean)
  ([`gate_bootstrap.hpp`](../../include/torqus/operation/bootstrap/gate_bootstrap.hpp),
  [`testvector.hpp`](../../include/torqus/utility/testvector.hpp)): with the
  test vector `testvector::generate(c)`, the output's phase is `mu / 2 + c`
  if the input's phase, rounded to a multiple of `1 / (2N)`, is in
  `[1/4, 3/4)`, and `mu / 2 - c` otherwise, plus `BlindRotate`'s error. The
  rounding moves the phase by at most `(1 + ∑ i, z i) / (4N)`
  (`tlwePhase_gateBootstrap`).

### Gate

- [`Dial.lean`](TorqusProofs/Gate/Dial.lean)
  ([`cipher.hpp`](../../include/torqus/cipher/cipher.hpp),
  [`dial.hpp`](../../include/torqus/cipher/dial.hpp)): a TLWE of phase
  `x / 4 + err` with `|err| < 1/8` reads as `x` through `Dial<4>`
  (`dialIndex_tlweDecrypt`).
- [`Gates.lean`](TorqusProofs/Gate/Gates.lean)
  ([`hom_and.hpp`](../../include/torqus/gate/hom_and.hpp),
  [`hom_or.hpp`](../../include/torqus/gate/hom_or.hpp),
  [`hom_and_not.hpp`](../../include/torqus/gate/hom_and_not.hpp),
  [`hom_xor.hpp`](../../include/torqus/gate/hom_xor.hpp)): for inputs of
  phase `x1 / 4 + e1` and `x2 / 4 + e2` whose errors stay within the margin,
  each gate outputs phase `(x1 op x2) / 4` plus an error of at most
  `gateErr`, `BlindRotate`'s bound plus `KeySwitch`'s (`tlwePhase_homAnd`,
  `tlwePhase_homOr`, `tlwePhase_homAndNot`, `tlwePhase_homXor`). With
  `Dial.lean`, a gate's output reads as its bit while `gateErr < 1/8`.

### Errors written out

For the variance proofs, the files above also write each error out as an
expression: the keys' noise weighted by the digits, plus each rounding error
as the integer `ZMod.valMinAbs` gives (`extProdNoise`, `extProdRound`,
`blindRotateErr`, `keySwitchNoise`, `gateTailErr`, ...). Each result above
has an `_err` version stating the error is that expression
(`trlwePhase_externalProduct_err`, `tlwePhase_homAnd_err`, ...), and
`abs_*_le` lemmas bound each part. These expressions are not C++ code;
review them with the results that use them.

## Error variance

[`Variance/Soundness.lean`](TorqusProofs/Variance/Soundness.lean) has one
theorem per operation. Each says that, under the hypotheses below, the
output's phase is its message plus an error, and that each coefficient of
that error, as a fraction of the Torus, has second moment at most what
`VarianceNoisePolicy`
([`variance_noise.hpp`](../../include/torqus/utility/analysis/variance_noise.hpp))
computes. Lean proves both that the error named is the output's and that
the bound is the model of the C++ function. A review checks the hypotheses,
and the models in
[`Variance/Policy.lean`](TorqusProofs/Variance/Policy.lean) against
`variance_noise.hpp`.

`μ[f]` is the expectation of `f`, `ω` an outcome of the random keys, and `μm`
the message of a TRGSW (`μ` is the measure).

| Hypothesis | Says |
| --- | --- |
| `GadgetParams word q B b l` | `B = 2^b`, `b ≥ 1`, `b * l ≤ q ≤ word` |
| `HasError s c m e` | the phase of `c` under `s` is `m + e` |
| `IsTrgsw b s μm E bk` | `bk` is a TRGSW of `μm` under `s` with rows' noise `E`, as `trgsw::encrypt` makes |
| `KeyNoise μ q E V` | each coefficient of `E` has mean 0, any two are uncorrelated, and each has `μ[(E / 2^q)^2] ≤ V` |
| `SampleNoise μ q E V` | the public key's samples' errors `E` are pairwise uncorrelated, and each has `μ[(E / 2^q)^2] ≤ V` |
| `UniformPick μ pick` | each choice of public-key encryption is `0` or `1`, of mean `1 / 2` |
| `SecondMomentLe μ q X v` | `μ[(X / 2^q)^2] ≤ v`, with `X` square integrable (Lean's integral of a function that is not is 0) |
| `Uncorrelated μ X Y` | `μ[X * Y] = 0` |
| `IndependenceHeuristic μ ρ X` | the rounding errors `ρ` are pairwise uncorrelated and each uncorrelated with `X` (Chillotti et al., Assumption 3.11) |
| `A ⟂ᵢ[μ] E` | `A` and `E` are independent |

In the table below, `V` and `V'` bound the bootstrap key's and the
key-switching key's noise, and

`ϑ(V) = 2 l N (B / 2)^2 V + (1 + N) ε^2`, with `ε = 2^-(b l + 1)`
(`cmux_vartheta`).

| Theorem | Output | Second moment at most | C++ | Chillotti et al. |
| --- | --- | --- | --- | --- |
| `add_variance`, `sub_variance` | message `m1 ± m2`, error `e1 ± e2` | `v1 + v2` | `VarianceNoisePolicy<Add>`, `<Sub>` | none |
| `publicEncrypt_variance` | message `m`, error `∑ i, pick i * E i` over `K` samples of noise `V` | `K / 2 * V` | `public_key_encryption_variance` | none |
| `externalProduct_variance` | message `μm * m`, error `externalProductErr` | `v + ϑ(V)` | `VarianceNoisePolicy<ExternalProduct>` | Corollary 3.14 |
| `cmux_variance` | the message `μm` selects, error `cmuxErr` | `max(v0, v1) + ϑ(V)` | `VarianceNoisePolicy<CMux>` | Lemma 3.16 |
| `blindRotate_variance` | message `X^((2N - b) % 2N + ∑ a_i z_i)` times `tv`'s phase, error `blindRotateErr` | `n ϑ(V)` | `VarianceNoisePolicy<BlindRotate>::from_key_variance` | Theorem 4.3 |
| `gateOutput_variance` | the gate's error `gateTailErr` | `n ϑ(V) + N t (K / 2)^2 V' + N ε'^2`, `ε' = 2^-(kb t + 1)` | `gate_output_variance` | Theorems 6.2 and 4.1 |
| `gateInput_variance` | the error `GateBootstrap` rotates by | `a1^2 v1 + a2^2 v2 + (n + 1) (1 / (4N))^2` | `gate_bootstrap_input_variance` | Section 6.1, Algorithm 9 |

Reading a gate's failure probability off a Gaussian, as
`gate_log2_failure_probability` does, is not proved.

The other files of `Variance/` hold the steps, which a review need not read:

- [`Probability.lean`](TorqusProofs/Variance/Probability.lean): the discrete
  σ-algebra on `Trlwe` and `Tlwe`, and the second moment of a sum of
  uncorrelated terms, of a product of independent ones and of a bounded one.
- [`Bootstrap.lean`](TorqusProofs/Variance/Bootstrap.lean) and
  [`Gate.lean`](TorqusProofs/Variance/Gate.lean): the bounds of the table
  above in units of `2^-q`, with the keys' noise as random variables
  (`integral_externalProductErr_sq_le`, `integral_gateTailErr_sq_le`, ...).
- [`Policy.lean`](TorqusProofs/Variance/Policy.lean), besides its models:
  each model, with `double` taken as `ℝ`, equals the bound above divided by
  `(2^q)^2` (`cmuxVartheta_eq`, `blindRotateVariance_eq`, ...).

## What the proofs assume

The proofs hold for the Lean models. That they say something about the C++
rests on the following, which Lean does not check. "Checked by" says what in
the C++ makes each one hold; "review" means nothing does.

Two hold for every model:

- Each model matches the C++ it mirrors. Checked by review, against the C++
  quoted in each docstring, and by the values in `Examples.lean`, taken from
  the C++ where it can be called.
- Lean's kernel and Mathlib are sound, at the versions pinned in
  [`lean-toolchain`](lean-toolchain) and
  [`lake-manifest.json`](lake-manifest.json).

### Integers and the Torus

| Assumption | Models | Checked by |
| --- | --- | --- |
| A `ModTorus<QBit, Word>` is `ZMod (2^QBit)`, as every operation masks its result to `QBit` bits. A `BasicUInt<Word>` operand (the schoolbook product's left operand, and the secret key coefficient `tlwe::decrypt` multiplies by) is taken modulo `2^QBit` too, as `BasicUInt * ModTorus` masks the product. | every model over a ring `R`: all but `Gadget.lean`, `ModSwitch.lean` and `Dial.lean` | review |
| A `GadgetRepr` or `KeySwitch` digit `d` is the `uint_for_t<Torus>` holding `d mod 2^w`; the model returns `d`, and multiplying by it is multiplying by `d` in `ZMod (2^QBit)`. | `gadgetDigit`, `keySwitchDigit`, `gadgetRepr`, `externalProduct`, `keySwitch` | review |
| A gadget base is a power of two, at least 2. | `gadgetDigit`, `keySwitchDigit` | concept: `decompose_concept`, `kst_concept` ([`concept/tfhe.hpp`](../../include/torqus/concept/tfhe.hpp)) |
| A gadget's digits fit in the Torus (`Bbit * l <= QBit`). | `gadgetDigit`, `keySwitchDigit`, `gadgetEntry` | `static_assert` in `GadgetRepr`, `KeySwitch`, `+= mu * gadget::matrix<B>` and `key_switch_key::generate` |
| `mod_switch`'s modulus `M` is `2^m`, with `m < 64`. | `modSwitch`, `modSwitchTorus` | `requires` (a power of two); `M` is a `uint64_t` and `ModInt<0>` does not compile |
| `mod_switch`'s Torus widths are at most 64, as it computes in `uint64_t`. | `modSwitch`, `modSwitchTorus`, `modSwitchTorusTorus` | `static_assert` in each `mod_switch` |
| A `ModInt<M>` holds a value below `M`, and `M = 2 * N` fits in `uint32_t`. The model takes `amount[i].value()` as is, where the C++ casts it to `uint32_t`, and `(-b).value()` as `(M - b) % M`. | `blindRotateAcc` | review |
| `ModTorus<q, Word>(raw, resolution)` is `floor(raw * 2^q / resolution) mod 2^q`, as its comment says; its long division is not modeled. | `torusOf` (the gates' `mu` and `1/8`, `Dial`'s `value_`) | review |
| A gate's `Torus` and `rTorus` are the same `ModTorus<q, Word>`. | `gateTail`, `homAnd`, `homOr`, `homAndNot`, `homXor` | compile error: `GateBootstrap::exec_impl` takes `mu` as an `rTorus`, which a `ModTorus` of another width does not convert to |
| A Torus a `Dial` reads is at most 64 bits wide, and `Resolution` is below `2^32`. | `dialIndex`, `nearestTick` | `static_assert` in `Dial::widen`; `Resolution` is a `uint32_t` |
| `rotate`'s `uint32_t m` and the model's natural number `m` agree, as only `m % (2N)` is used. | `rotate`, `trlweRotate` | review |
| Index arithmetic does not overflow `size_t`: `i + j` in the schoolbook product, `i + 2N - m'` in `rotate`, `N + p - i` in `SampleExtract`. | `schoolbookAccumulate`, `rotate`, `sampleExtract` | review |
| `SampleExtract`'s `p` is below `N`; the model takes `p` in `Fin N`. | `sampleExtract` | exception: `std::out_of_range` |

### Containers and `PolyMul`

| Assumption | Models | Checked by |
| --- | --- | --- |
| `Vector` and `Poly` add and subtract coefficient by coefficient. The models follow the scalar loop of `simd_ops::add_assign` and `sub_assign` ([`simd_ops.hpp`](../../include/torqus/algebra/detail/simd_ops.hpp)); the NEON lanes used in its place are not proved to compute the same. | `schoolbookAddAssign`, `schoolbookSubAssign`, `trlweDecrypt`, `tlweAdd`, `tlweSub`, `trlweAdd`, `trlweSub`, `tlwePublicEncrypt` | review |
| A default `Poly` or `Vector`, and so a default `TRLWE`, `TRGSW` and a default `TLWE`'s `a()`, has every coefficient 0, as `Container` allocates with `make_unique<raw_value_type[]>(Size)`. | `trgswEncrypt`, `bootstrapKeyGenerate`, `gateBootstrap`, `keySwitch`, `gateTail`, `homAnd`, `homOr`, `homAndNot`, `tlwePublicEncrypt` | review |
| A default `ModTorus`, and so a default `TLWE`'s `b()`, is 0 ([`torus.hpp`](../../include/torqus/primitive/torus.hpp)). | `tlweEncrypt`, `tlwePublicEncrypt` | review |
| A `PolyMul` other than `SchoolbookPolyMul` meets `PolyMul.Sums` for the `2 * l` products of each sum and digits at most `B / 2`, as its `can_accumulate` claims. | `externalProduct` | `static_assert` on `can_accumulate` checks that the scheme claims it; proving the claim is the scheme's job |
| A `TRGSW<Torus, N, l, PolyMul>` holds `PolyMul::forward` of each row of the TRGSW it was made from (`bootstrap_key::prepare`). | `externalProduct` | review |

### Randomness and `double` (variance results only)

| Assumption | Hypotheses | Checked by |
| --- | --- | --- |
| Each round's bootstrap-key noise is independent of the rounds before it, and the key-switching key's of the bootstrap key's. Each key's noise coefficients have mean 0, are pairwise uncorrelated and have second moment at most `V` (or `V'`). `gaussian_noise` ([`randomize.hpp`](../../include/torqus/algebra/utility/randomize.hpp)) rounds each sample to `2^-q`; `VarianceNoisePolicy` takes `V` as `alpha^2`, leaving out that rounding's at most `2^-2q / 4`. | `hE`, `hind`, `hE'`, `hind'` | review; independence rests on the random engine |
| The Independence Heuristic (Chillotti et al., Assumption 3.11): each round's decomposition rounding errors are pairwise uncorrelated and uncorrelated with the error so far, and so are the key switch's with `GateBootstrap`'s error. They are determined by the noise before them, so this is not proved. | `hH`, `hH'` | a heuristic, as in the paper |
| The public key's samples' errors are pairwise uncorrelated and have second moment at most `V`. Public-key encryption's choices `bit(eng_.get())` are each `0` or `1` with probability `1 / 2`, and independent of the samples' errors: the key's holder made the samples, and the encrypting party draws the choices with its own engine. | `hE`, `hpick`, `hind` of `publicEncrypt_variance` | review; independence rests on the random engines |
| The two inputs of `Add` and `Sub` have uncorrelated errors. They may come from earlier operations under the same keys, so this is not proved. | `h12` of `add_variance`, `sub_variance` | an assumption on the inputs |
| A gate's two inputs' errors are uncorrelated, and `mod_switch<2N>`'s rounding errors of their sum are pairwise uncorrelated and uncorrelated with both. The inputs are often earlier gates' outputs under the same keys, so this is not proved. | `h12`, `hH1`, `hH2` of `gateInput_variance` | a heuristic, as in the paper |
| `VarianceNoisePolicy`'s `double` arithmetic computes the real numbers it stands for: its rounding is not modeled, `std::ldexp(1.0, -k)` is `2^-k`, and `uint32_t` products such as `N * t` do not wrap. | the models in `Variance/Policy.lean` | review; `double`'s rounding error is relative, about `2^-53` per operation |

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
  the graph, its entry to [What is proved](#what-is-proved), and any new
  assumption to [What the proofs assume](#what-the-proofs-assume).
- Follow [Mathlib's style](https://leanprover-community.github.io/contribute/style.html):
  its file header, naming and 100-column lines.
