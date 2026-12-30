/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Variance.Gate

/-!
# VarianceNoisePolicy computes the variance bounds

`include/torqus/utility/analysis/variance_noise.hpp` computes the bounds of
`Variance/Bootstrap.lean` and `Variance/Gate.lean` in `double`, in units of the
Torus (`1`), where those are in units of `2^-q`. With `double` taken as `ℝ`,
each of its functions here equals the bound there, divided by `(2^q)^2`, when
the key variances it takes are `V / (2^q)^2` and `V' / (2^q)^2` and the input
variances `v1 / (2^q)^2` and `v2 / (2^q)^2`. `double`'s rounding is not
modeled.
-/

@[expose] public section

namespace Torqus

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

`include/torqus/utility/analysis/variance_noise.hpp`, with `double` taken as `ℝ`,
`std::bit_width(x)` as `x.size` and `std::ldexp(1.0, -k)` as `2^(-k)`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `variance_noise_detail::gadget_eps<B, l>()`.
```cpp
return std::ldexp(1.0, -static_cast<int>(std::bit_width(B - 1) * l + 1));
``` -/
noncomputable def gadgetEps (B l : ℕ) : ℝ := (2 : ℝ) ^ (-(((B - 1).size * l + 1 : ℕ) : ℤ))

/-- `variance_noise_detail::cmux_vartheta<N, B, l>(selector_variance)`.
```cpp
double beta = static_cast<double>(B) / 2.0;
double eps = gadget_eps<B, l>();
return 2.0 * l * N * (beta * beta) * selector_variance +
       (1.0 + N) * eps * eps;
``` -/
noncomputable def cmuxVartheta (N B l : ℕ) (selectorVariance : ℝ) : ℝ :=
  let beta : ℝ := (B : ℝ) / 2
  let eps := gadgetEps B l
  2 * l * N * (beta * beta) * selectorVariance + (1 + N) * eps * eps

/-- `VarianceNoisePolicy<Add<Params>>::compute`, and `Sub`'s, which is the same,
with the variances of `lhs` and `rhs` as arguments.
```cpp
return lhs_variance + rhs_variance;
``` -/
noncomputable def addVariance (lhsVariance rhsVariance : ℝ) : ℝ :=
  lhsVariance + rhsVariance

/-- `public_key_encryption_variance<PkSamples>(sample_variance)`, with `K` for
`PkSamples`.
```cpp
return PkSamples / 2.0 * sample_variance;
``` -/
noncomputable def publicKeyEncryptionVariance (K : ℕ) (sampleVariance : ℝ) : ℝ :=
  K / 2 * sampleVariance

/-- `VarianceNoisePolicy<ExternalProduct<Rlwe, Decomp>>::compute`, with the
variances of the TRGSW `lhs` and the TRLWE `rhs` as arguments.
```cpp
return variance_noise_detail::cmux_vartheta<N, B, l>(lhs_variance) +
       rhs_variance;
``` -/
noncomputable def externalProductVariance (N B l : ℕ) (lhsVariance rhsVariance : ℝ) : ℝ :=
  cmuxVartheta N B l lhsVariance + rhsVariance

/-- `VarianceNoisePolicy<CMux<Rlwe, Decomp, ExtProd>>::compute`, with the
variances of `selector`, `lhs` and `rhs` as arguments.
```cpp
return std::max(lhs_variance, rhs_variance) +
       variance_noise_detail::cmux_vartheta<N, B, l>(selector_variance);
``` -/
noncomputable def cmuxVariance (N B l : ℕ) (selectorVariance lhsVariance rhsVariance : ℝ) : ℝ :=
  max lhsVariance rhsVariance + cmuxVartheta N B l selectorVariance

/-- `VarianceNoisePolicy<BlindRotate<Lwe, Rlwe, Decomp, ExtProd>>::from_key_variance`,
`n = Lwe::n`, `N = Rlwe::N`, `B = Decomp::B`, `l = Decomp::l`.
```cpp
return static_cast<double>(n) *
       variance_noise_detail::cmux_vartheta<N, B, l>(bk_variance);
``` -/
noncomputable def blindRotateVariance (n N B l : ℕ) (bkVariance : ℝ) : ℝ :=
  n * cmuxVartheta N B l bkVariance

/-- `VarianceNoisePolicy<KeySwitch<Src, Dst, Kst>>::eps()`, `K = Kst::K`,
`t = Kst::t`.
```cpp
static constexpr uint32_t Kbit = std::bit_width(K - 1);
return std::ldexp(1.0, -static_cast<int>(Kbit * t + 1));
``` -/
noncomputable def keySwitchEps (K t : ℕ) : ℝ := (2 : ℝ) ^ (-(((K - 1).size * t + 1 : ℕ) : ℤ))

/-- `VarianceNoisePolicy<KeySwitch<Src, Dst, Kst>>::mod_switch_variance()`,
`N = Src::n`, `srcQ = SrcTorus::qbit`, `dstQ = DstTorus::qbit`.
```cpp
if constexpr (DstTorus::qbit < SrcTorus::qbit) {
  double eps_ms = std::ldexp(1.0, -static_cast<int>(DstTorus::qbit + 1));
  return (N + 1.0) * eps_ms * eps_ms;
} else {
  return 0.0;
}
``` -/
noncomputable def keySwitchModSwitchVariance (N srcQ dstQ : ℕ) : ℝ :=
  if dstQ < srcQ then
    let epsMs : ℝ := (2 : ℝ) ^ (-((dstQ + 1 : ℕ) : ℤ))
    (N + 1) * epsMs * epsMs
  else 0

/-- `VarianceNoisePolicy<KeySwitch<Src, Dst, Kst>>::from_key_variance`.
```cpp
double beta = static_cast<double>(K) / 2.0;
return N * t * (beta * beta) * ksk_variance + N * eps() * eps() +
       mod_switch_variance();
``` -/
noncomputable def keySwitchVariance (N K t srcQ dstQ : ℕ) (kskVariance : ℝ) : ℝ :=
  let beta : ℝ := (K : ℝ) / 2
  N * t * (beta * beta) * kskVariance + N * keySwitchEps K t * keySwitchEps K t +
    keySwitchModSwitchVariance N srcQ dstQ

/-- `gate_output_variance<Lwe, Rlwe, Decomp, Kst>()` with its two key
variances as arguments: `GateBootstrap`'s `from_key_variance` is
`BlindRotate`'s, and the key switch is from `ExtractedLwe<Rlwe>` (`N`
coefficients, `Rlwe`'s Torus) to `Lwe`.
```cpp
return VarianceNoisePolicy<torqus::bootstrap::GateBootstrap<
           Lwe, Rlwe, Decomp>>::from_key_variance(bk_variance) +
       VarianceNoisePolicy<torqus::leveled::KeySwitch<
           ExtractedLwe<Rlwe>, Lwe, Kst>>::from_key_variance(ksk_variance);
``` -/
noncomputable def gateOutputVariance (n N B l K t rQ q : ℕ) (bkVariance kskVariance : ℝ) : ℝ :=
  blindRotateVariance n N B l bkVariance + keySwitchVariance N K t rQ q kskVariance

/-- The gates `GateNoiseShape` is specialized for; only its coefficient squares
are modeled. -/
inductive GateKind
  | homAnd
  | homOr
  | homAndNot
  | homXor

/-- `GateNoiseShape<Gate>::lhs_coefficient_square`: `4.0` for `HomXor`, `1.0`
for the others. -/
noncomputable def GateKind.lhsCoefficientSquare : GateKind → ℝ
  | .homXor => 4
  | _ => 1

/-- `GateNoiseShape<Gate>::rhs_coefficient_square`: `4.0` for `HomXor`, `1.0`
for the others. -/
noncomputable def GateKind.rhsCoefficientSquare : GateKind → ℝ
  | .homXor => 4
  | _ => 1

/-- `modswitch_variance<Lwe, Rlwe>()`, `n = Lwe::n`, `N = Rlwe::N`,
`q = Lwe::torus_type::qbit`.
```cpp
constexpr uint32_t log2_m = std::bit_width(2 * Rlwe::N - 1);
if constexpr (Lwe::torus_type::qbit <= log2_m) {
  return 0.0;
} else {
  double step = 1.0 / (4.0 * Rlwe::N);
  return (Lwe::n + 1.0) * step * step;
}
``` -/
noncomputable def gateModswitchVariance (n N q : ℕ) : ℝ :=
  if q ≤ (2 * N - 1).size then 0
  else
    let step : ℝ := 1 / (4 * N)
    (n + 1) * step * step

/-- `gate_bootstrap_input_variance<Gate>(lhs_variance, rhs_variance)`.
```cpp
return Shape::lhs_coefficient_square * lhs_variance +
       Shape::rhs_coefficient_square * rhs_variance +
       modswitch_variance<typename gate_params<Gate>::lwe,
                          typename gate_params<Gate>::rlwe>();
``` -/
noncomputable def gateBootstrapInputVariance (g : GateKind) (n N q : ℕ)
    (lhsVariance rhsVariance : ℝ) : ℝ :=
  g.lhsCoefficientSquare * lhsVariance + g.rhsCoefficientSquare * rhsVariance +
    gateModswitchVariance n N q

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `2^(-(b * l + 1)) = 2^(q - b * l) / 2 / 2^q` for `b * l ≤ q`. -/
private theorem two_zpow_eq {b l q : ℕ} (hl : b * l ≤ q) :
    (2 : ℝ) ^ (-((b * l + 1 : ℕ) : ℤ)) = (2 : ℝ) ^ (q - b * l) / 2 / (2 : ℝ) ^ q := by
  rw [zpow_neg, zpow_natCast, pow_sub₀ _ two_ne_zero hl, pow_succ]
  field_simp

private theorem eps_sq_eq {B b l q : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) :
    (2 : ℝ) ^ (-(((B - 1).size * l + 1 : ℕ) : ℤ)) * (2 : ℝ) ^ (-(((B - 1).size * l + 1 : ℕ) : ℤ)) =
      ((2 : ℝ) ^ (q - b * l) / 2) ^ 2 / ((2 : ℝ) ^ q) ^ 2 := by
  rw [hB, size_two_pow_sub_one hb, two_zpow_eq hl]
  ring

private theorem half_cast {B b : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b) :
    (((B / 2 : ℕ) : ℝ)) = (B : ℝ) / 2 := by
  subst hB
  obtain ⟨c, rfl⟩ : ∃ c, b = c + 1 := ⟨b - 1, by omega⟩
  rw [pow_succ, Nat.mul_div_cancel _ two_pos]
  push_cast
  ring

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: steps of `Variance/Soundness.lean`

The results of `Variance/Soundness.lean` use these to turn the bounds into the
models' values. A review reads those instead; Lean checks these.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `cmux_vartheta` at `V / (2^q)^2` is the `vartheta` of
`integral_extProdErr_sq_le` over `(2^q)^2`. -/
theorem cmuxVartheta_eq {N B b l q : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (V : ℝ) :
    cmuxVartheta N B l (V / ((2 : ℝ) ^ q) ^ 2) =
      (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) + (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) /
        ((2 : ℝ) ^ q) ^ 2 := by
  simp only [cmuxVartheta, gadgetEps]
  rw [mul_assoc (1 + (N : ℝ)), eps_sq_eq hB hb hl, half_cast hB hb]
  field_simp

/-- `Add`'s and `Sub`'s `compute` at `v1 / (2^q)^2` and `v2 / (2^q)^2` is the
bound of `integral_trlweAddErr_sq_le` and `integral_trlweSubErr_sq_le` over
`(2^q)^2`. -/
theorem addVariance_eq {q : ℕ} (v1 v2 : ℝ) :
    addVariance (v1 / ((2 : ℝ) ^ q) ^ 2) (v2 / ((2 : ℝ) ^ q) ^ 2) =
      (v1 + v2) / ((2 : ℝ) ^ q) ^ 2 := by
  rw [addVariance, add_div]

/-- `ExternalProduct`'s `compute` at `V / (2^q)^2` and `v / (2^q)^2` is
`integral_externalProductErr_sq_le`'s bound over `(2^q)^2`. -/
theorem externalProductVariance_eq {N B b l q : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b)
    (hl : b * l ≤ q) (V v : ℝ) :
    externalProductVariance N B l (V / ((2 : ℝ) ^ q) ^ 2) (v / ((2 : ℝ) ^ q) ^ 2) =
      (v + (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) +
        (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2)) / ((2 : ℝ) ^ q) ^ 2 := by
  rw [externalProductVariance, cmuxVartheta_eq hB hb hl]
  ring

/-- `CMux`'s `compute` at `V / (2^q)^2`, `v0 / (2^q)^2` and `v1 / (2^q)^2` is
`integral_cmuxErr_sq_le`'s bound over `(2^q)^2`. -/
theorem cmuxVariance_eq {N B b l q : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q)
    (V v0 v1 : ℝ) :
    cmuxVariance N B l (V / ((2 : ℝ) ^ q) ^ 2) (v0 / ((2 : ℝ) ^ q) ^ 2)
        (v1 / ((2 : ℝ) ^ q) ^ 2) =
      (max v0 v1 + (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) +
        (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2)) / ((2 : ℝ) ^ q) ^ 2 := by
  rw [cmuxVariance, cmuxVartheta_eq hB hb hl, max_div_div_right (by positivity)]
  ring

/-- `BlindRotate`'s `from_key_variance` at `V / (2^q)^2` is
`integral_blindRotateErr_sq_le`'s bound over `(2^q)^2`. -/
theorem blindRotateVariance_eq {n N B b l q : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q)
    (V : ℝ) :
    blindRotateVariance n N B l (V / ((2 : ℝ) ^ q) ^ 2) =
      (n * (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) + (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2))
        / ((2 : ℝ) ^ q) ^ 2 := by
  rw [blindRotateVariance, cmuxVartheta_eq hB hb hl, mul_div_assoc]

/-- `gate_output_variance` at `V / (2^q)^2` and `V' / (2^q)^2`, with the key
switch from and to the same `ModTorus<q>`, is `integral_gateTailErr_sq_le`'s
bound over `(2^q)^2`. -/
theorem gateOutputVariance_eq {n N B b l K kb t q : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b)
    (hl : b * l ≤ q) (hK : K = 2 ^ kb) (hkb : 1 ≤ kb) (ht : kb * t ≤ q) (V V' : ℝ) :
    gateOutputVariance n N B l K t q q (V / ((2 : ℝ) ^ q) ^ 2) (V' / ((2 : ℝ) ^ q) ^ 2) =
      (n * (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) + (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) +
        (N * t * (((K / 2 : ℕ) : ℝ) ^ 2 * V') + N * ((2 : ℝ) ^ (q - kb * t) / 2) ^ 2)) /
        ((2 : ℝ) ^ q) ^ 2 := by
  rw [gateOutputVariance, blindRotateVariance_eq hB hb hl]
  simp only [keySwitchVariance, keySwitchModSwitchVariance, keySwitchEps, lt_irrefl, ite_false,
    add_zero]
  rw [mul_assoc (N : ℝ) ((2 : ℝ) ^ (-(((K - 1).size * t + 1 : ℕ) : ℤ))), eps_sq_eq hK hkb ht,
    half_cast hK hkb]
  field_simp

/-- `gate_bootstrap_input_variance` at `v1 / (2^q)^2` and `v2 / (2^q)^2`, for a
gate whose coefficients' squares are `GateNoiseShape`'s, `2N = 2^m` narrower
than the Torus, is `integral_gateInput_sq_le`'s bound over `(2^q)^2`. -/
theorem gateBootstrapInputVariance_eq {n N m q : ℕ} (hM : 2 * N = 2 ^ m) (hmq : m < q)
    (g : GateKind) (a1 a2 : ℤ) (h1 : (a1 : ℝ) ^ 2 = g.lhsCoefficientSquare)
    (h2 : (a2 : ℝ) ^ 2 = g.rhsCoefficientSquare) (v1 v2 : ℝ) :
    gateBootstrapInputVariance g n N q (v1 / ((2 : ℝ) ^ q) ^ 2) (v2 / ((2 : ℝ) ^ q) ^ 2) =
      ((a1 : ℝ) ^ 2 * v1 + (a2 : ℝ) ^ 2 * v2 + (1 + n) * ((2 : ℝ) ^ (q - m) / 2) ^ 2) /
        ((2 : ℝ) ^ q) ^ 2 := by
  have hm : 1 ≤ m := by
    rcases Nat.eq_zero_or_pos m with rfl | h
    · omega
    · exact h
  have hsize : (2 * N - 1).size = m := by rw [hM]; exact size_two_pow_sub_one hm
  have hN : (4 * N : ℝ) = 2 * 2 ^ m := by
    have : ((2 * N : ℕ) : ℝ) = ((2 ^ m : ℕ) : ℝ) := by rw [hM]
    push_cast at this
    linarith
  simp only [gateBootstrapInputVariance, gateModswitchVariance, hsize, not_le.mpr hmq, ite_false,
    ← h1, ← h2]
  rw [hN, pow_sub₀ _ two_ne_zero hmq.le]
  field_simp
  ring


end Torqus
