/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Variance.Bootstrap
public import TorqusProofs.Gate.Gates

/-!
# The variance of a gate's output and of its input to GateBootstrap

What `gate_output_variance` and `gate_bootstrap_input_variance`
(`include/torqus/utility/analysis/variance_noise.hpp`) compute. A gate's output
error `gateTailErr` (`Gate/Gates.lean`) is `GateBootstrap`'s, BlindRotate's at one
coefficient, plus `KeySwitch`'s: its second moment is at most BlindRotate's
bound (`Variance/Bootstrap.lean`) plus `N * t * (K / 2)^2 * V' + N * ε'^2`,
`ε' = 2^(q - kb * t) / 2`, with `V'` that of the key-switching key's noise.

A gate adds its inputs as `a1 * c1 + a2 * c2` plus a constant, and
`GateBootstrap` rounds the sum's coefficients to multiples of `1 / (2N)`. With
the inputs' errors `e1` and `e2` of second moment at most `v1` and `v2`, the
error `GateBootstrap` rotates by has second moment at most
`a1^2 v1 + a2^2 v2 + (1 + n) ε^2`, `ε = 2^(q - m) / 2` and `2N = 2^m`. Errors
are integers, in units of `2^-q`.

That the key switch's rounding errors are uncorrelated with each other and
with `GateBootstrap`'s error, that `e1` and `e2` are uncorrelated, and that the
rounding errors to multiples of `1 / (2N)` are uncorrelated with each other
and with `e1` and `e2`, are hypotheses (the Independence Heuristic, as in
`Variance/Bootstrap.lean`). The rounding errors' second moments need no hypothesis.
-/
@[expose] public section

namespace Torqus

open MeasureTheory ProbabilityTheory

variable {Ω : Type*} [MeasurableSpace Ω] {μ : Measure Ω}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: what the results mention

Not C++ code: the rounding errors the hypotheses name.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `mod_switch<2N>`'s rounding error, `2N = 2^m`, at each coefficient of the
TLWE `GateBootstrap` takes: `b()` at `none`, `a()[i]` at `some i`.
`gateBootstrapRound` is `none`'s minus `z i` times `some i`'s. -/
def gateInputRound {n : ℕ} (word q N m : ℕ) (c : Tlwe (ZMod (2 ^ q)) n) :
    Option (Fin n) → ℤ
  | none => modSwitchTorusRound word q (2 * N) m c.b.val
  | some i => modSwitchTorusRound word q (2 * N) m (c.a i).val

section GateDefs

variable {N l : ℕ}

/-- The test vector `gateTail` blind-rotates: `testvector::generate(mu / 2)`,
`mu = 1/4`. -/
def gateTestVector (q : ℕ) : Trlwe (ZMod (2 ^ q)) N :=
  ⟨0, testVector (((torusOf q 1 4).val / 2 : ℕ) : ZMod (2 ^ q))⟩

/-- The `amount` `gateBootstrap` computes from `combined`. -/
def gateAmount {n : ℕ} (word q : ℕ) (combined : Tlwe (ZMod (2 ^ q)) n) : Fin (n + 1) → ℕ :=
  fun i => if h : (i : ℕ) < n then modSwitchTorus word q (2 * N) (combined.a ⟨i, h⟩).val
    else modSwitchTorus word q (2 * N) combined.b.val

/-- `KeySwitch`'s digits' rounding error of each `a()[i]` of `gateTail`'s
`GateBootstrap` output. -/
def gateKeySwitchRound [NeZero N] {n : ℕ} (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N)
    (word B l K kb t : ℕ) (combined : Tlwe (ZMod (2 ^ q)) n)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (i : Fin N) : ℤ :=
  keySwitchDigitRound word q K kb t (modSwitchTorusTorus word q q
    ((gateBootstrap q P word B l word q (torusOf q 1 4) (gateTestVector q) combined bk).a i).val)

end GateDefs

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

section Proofs

variable {n : ℕ} [IsProbabilityMeasure μ]

private theorem gateBootstrapRound_eq_sum {N : ℕ} (word q m : ℕ) (c : Tlwe (ZMod (2 ^ q)) n)
    (z : Fin n → ℕ) :
    (gateBootstrapRound (N := N) word q m c z : ℝ) =
      ∑ x : Option (Fin n), (x.elim 1 fun i => -(z i : ℝ)) * gateInputRound word q N m c x := by
  rw [Fintype.sum_option]
  simp [gateBootstrapRound, gateInputRound, sub_eq_add_neg, Finset.sum_neg_distrib]

private theorem abs_gateInputRound_le {N word q m : ℕ} (hM : 2 * N = 2 ^ m) (hq : q ≤ word)
    (hw : word ≤ 64) (hmq : m < q) (c : Tlwe (ZMod (2 ^ q)) n) (x : Option (Fin n)) :
    |(gateInputRound word q N m c x : ℝ)| ≤ (2 : ℝ) ^ (q - m) / 2 := by
  have h : 2 * |gateInputRound word q N m c x| ≤ 2 ^ (q - m) := by
    cases x with
    | none => exact modSwitchTorusRound_abs hM hq hw hmq (ZMod.val_lt _)
    | some i => exact modSwitchTorusRound_abs hM hq hw hmq (ZMod.val_lt _)
  have h' : (2 : ℝ) * |(gateInputRound word q N m c x : ℝ)| ≤ (2 : ℝ) ^ (q - m) := by
    rw [← Int.cast_abs]
    exact_mod_cast h
  linarith

/-- `X` plus `∑ x, w x * ρ x`, `|w| ≤ 1`, with the `ρ`s at most `ε`, uncorrelated
with each other and with `X`: second moment at most `E[X^2] + (1 + n) ε^2`. -/
private theorem integral_sq_add_round_le {X : Ω → ℝ} (hX : MemLp X 2 μ)
    {ρ : Ω → Option (Fin n) → ℝ} (hρm : ∀ x, AEStronglyMeasurable (fun ω => ρ ω x) μ) {ε : ℝ}
    (hε : ∀ ω x, |ρ ω x| ≤ ε) (hρρ : ∀ x y, x ≠ y → ∫ ω, ρ ω x * ρ ω y ∂μ = 0)
    (hρX : ∀ x, ∫ ω, ρ ω x * X ω ∂μ = 0) (w : Option (Fin n) → ℝ) (hw : ∀ x, |w x| ≤ 1) :
    MemLp (fun ω => X ω + ∑ x, w x * ρ ω x) 2 μ ∧
      ∫ ω, (X ω + ∑ x, w x * ρ ω x) ^ 2 ∂μ ≤ ∫ ω, X ω ^ 2 ∂μ + (1 + n) * ε ^ 2 := by
  have hL : ∀ x, MemLp (fun ω => ρ ω x) 2 μ := fun x => memLp_of_abs_le (hρm x) (hε · x) 2
  have hT : ∀ x, MemLp (fun ω => w x * ρ ω x) 2 μ := fun x => (hL x).const_mul _
  have hS : MemLp (fun ω => ∑ x, w x * ρ ω x) 2 μ := memLp_finsetSum _ fun x _ => hT x
  refine ⟨hX.add hS, ?_⟩
  rw [integral_sq_add_of_integral_mul_eq_zero hX hS, integral_sq_sum_of_uncorrelated _ _ hT]
  · have h : ∑ x : Option (Fin n), ∫ ω, (w x * ρ ω x) ^ 2 ∂μ ≤
        ∑ _x : Option (Fin n), ε ^ 2 := by
      refine Finset.sum_le_sum fun x _ => integral_sq_le_of_abs_le fun ω => ?_
      rw [abs_mul]
      calc |w x| * |ρ ω x| ≤ 1 * ε := mul_le_mul (hw x) (hε ω x) (abs_nonneg _) zero_le_one
        _ = ε := one_mul ε
    simp only [Finset.sum_const, Finset.card_univ, Fintype.card_option, Fintype.card_fin,
      nsmul_eq_mul] at h
    push_cast at h
    linarith
  · intro x _ y _ hxy
    rw [show (fun ω => w x * ρ ω x * (w y * ρ ω y)) = fun ω => (w x * w y) * (ρ ω x * ρ ω y) by
      funext ω; ring, integral_const_mul, hρρ x y hxy, mul_zero]
  · simp only [Finset.mul_sum]
    rw [integral_finsetSum (f := fun x ω => X ω * (w x * ρ ω x)) _ fun x _ =>
      (hX.integrable_mul (hT x) : Integrable (fun ω => X ω * (w x * ρ ω x)) μ)]
    refine Finset.sum_eq_zero fun x _ => ?_
    rw [show (fun ω => X ω * (w x * ρ ω x)) = fun ω => w x * (ρ ω x * X ω) by funext ω; ring,
      integral_const_mul, hρX x, mul_zero]

/-- `a1 * e1 + a2 * e2 + gateBootstrapRound` for the TLWE `c`, with the
rounding errors `ρ` of `c` uncorrelated with each other, `e1` and `e2`, and
`e1` and `e2` uncorrelated: square integrable, second moment at most
`a1^2 v1 + a2^2 v2 + (1 + n) ε^2`. -/
theorem gateInput_memLp_and_sq_le {N word q m : ℕ} (hq : q ≤ word) (hw : word ≤ 64)
    (hM : 2 * N = 2 ^ m) (hmq : m < q) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (c : Ω → Tlwe (ZMod (2 ^ q)) n) (hcm : Measurable c) (a1 a2 : ℤ) (e1 e2 : Ω → ℤ)
    (he1L : MemLp (fun ω => (e1 ω : ℝ)) 2 μ) (he2L : MemLp (fun ω => (e2 ω : ℝ)) 2 μ)
    {v1 v2 : ℝ} (hv1 : ∫ ω, (e1 ω : ℝ) ^ 2 ∂μ ≤ v1) (hv2 : ∫ ω, (e2 ω : ℝ) ^ 2 ∂μ ≤ v2)
    (he12 : ∫ ω, (e1 ω : ℝ) * e2 ω ∂μ = 0)
    (ρ : Ω → Option (Fin n) → ℤ) (hρ : ∀ ω, ρ ω = gateInputRound word q N m (c ω))
    (hρρ : ∀ x y, x ≠ y → ∫ ω, (ρ ω x : ℝ) * ρ ω y ∂μ = 0)
    (hρe1 : ∀ x, ∫ ω, (ρ ω x : ℝ) * e1 ω ∂μ = 0) (hρe2 : ∀ x, ∫ ω, (ρ ω x : ℝ) * e2 ω ∂μ = 0) :
    MemLp (fun ω => ((a1 * e1 ω + a2 * e2 ω + gateBootstrapRound (N := N) word q m (c ω) z : ℤ) :
        ℝ)) 2 μ ∧
      ∫ ω, ((a1 * e1 ω + a2 * e2 ω + gateBootstrapRound (N := N) word q m (c ω) z : ℤ) : ℝ) ^ 2
        ∂μ ≤ (a1 : ℝ) ^ 2 * v1 + (a2 : ℝ) ^ 2 * v2 + (1 + n) * ((2 : ℝ) ^ (q - m) / 2) ^ 2 := by
  set X : Ω → ℝ := fun ω => (a1 : ℝ) * e1 ω + (a2 : ℝ) * e2 ω with hXdef
  have h1 : MemLp (fun ω => (a1 : ℝ) * e1 ω) 2 μ := he1L.const_mul _
  have h2 : MemLp (fun ω => (a2 : ℝ) * e2 ω) 2 μ := he2L.const_mul _
  have hX : MemLp X 2 μ := h1.add h2
  have hXsq : ∫ ω, X ω ^ 2 ∂μ ≤ (a1 : ℝ) ^ 2 * v1 + (a2 : ℝ) ^ 2 * v2 := by
    rw [hXdef, integral_sq_add_of_integral_mul_eq_zero h1 h2]
    · rw [show (fun ω => ((a1 : ℝ) * e1 ω) ^ 2) = fun ω => (a1 : ℝ) ^ 2 * (e1 ω : ℝ) ^ 2 by
          funext ω; ring,
        show (fun ω => ((a2 : ℝ) * e2 ω) ^ 2) = fun ω => (a2 : ℝ) ^ 2 * (e2 ω : ℝ) ^ 2 by
          funext ω; ring, integral_const_mul, integral_const_mul]
      have := mul_le_mul_of_nonneg_left hv1 (sq_nonneg (a1 : ℝ))
      have := mul_le_mul_of_nonneg_left hv2 (sq_nonneg (a2 : ℝ))
      linarith
    · rw [show (fun ω => (a1 : ℝ) * e1 ω * ((a2 : ℝ) * e2 ω)) =
          fun ω => ((a1 : ℝ) * a2) * ((e1 ω : ℝ) * e2 ω) by funext ω; ring,
        integral_const_mul, he12, mul_zero]
  have hρm : Measurable ρ := by
    rw [show ρ = (fun c' => gateInputRound word q N m c') ∘ c from funext hρ]
    exact (measurable_of_countable _).comp hcm
  have hρm' : ∀ x, AEStronglyMeasurable (fun ω => (ρ ω x : ℝ)) μ := fun x =>
    ((measurable_of_countable (fun e : Option (Fin n) → ℤ => (e x : ℝ))).comp
      hρm).aestronglyMeasurable
  have hε : ∀ ω x, |(ρ ω x : ℝ)| ≤ (2 : ℝ) ^ (q - m) / 2 := fun ω x => by
    rw [hρ ω]; exact abs_gateInputRound_le hM hq hw hmq _ x
  have hρX : ∀ x, ∫ ω, (ρ ω x : ℝ) * X ω ∂μ = 0 := fun x => by
    have hL : MemLp (fun ω => (ρ ω x : ℝ)) 2 μ := memLp_of_abs_le (hρm' x) (hε · x) 2
    rw [hXdef, show (fun ω => (ρ ω x : ℝ) * ((a1 : ℝ) * e1 ω + (a2 : ℝ) * e2 ω)) =
        fun ω => (a1 : ℝ) * ((ρ ω x : ℝ) * e1 ω) + (a2 : ℝ) * ((ρ ω x : ℝ) * e2 ω) by
          funext ω; ring,
      integral_add (f := fun ω => (a1 : ℝ) * ((ρ ω x : ℝ) * e1 ω))
        (g := fun ω => (a2 : ℝ) * ((ρ ω x : ℝ) * e2 ω))
        ((hL.integrable_mul he1L).const_mul _) ((hL.integrable_mul he2L).const_mul _),
      integral_const_mul, integral_const_mul, hρe1, hρe2]
    ring
  have hwz : ∀ x : Option (Fin n), |x.elim (1 : ℝ) fun i => -(z i : ℝ)| ≤ 1 := by
    rintro (_ | i)
    · simp
    · simp only [Option.elim_some, abs_neg, Nat.abs_cast]
      exact_mod_cast hz i
  have e : (fun ω => ((a1 * e1 ω + a2 * e2 ω + gateBootstrapRound (N := N) word q m (c ω) z : ℤ) :
      ℝ)) = fun ω => X ω + ∑ x, (x.elim 1 fun i => -(z i : ℝ)) * (ρ ω x : ℝ) := by
    funext ω
    rw [hρ ω]
    push_cast
    rw [gateBootstrapRound_eq_sum]
  obtain ⟨hL, hle⟩ := integral_sq_add_round_le hX hρm' hε hρρ hρX _ hwz
  have hI := congrArg (fun f : Ω → ℝ => ∫ ω, f ω ^ 2 ∂μ) e
  rw [e, hI]
  exact ⟨hL, by linarith⟩

end Proofs

section GateTail

variable {N l : ℕ} [IsProbabilityMeasure μ]

/-- `gateTailErr` is square integrable, of second moment at most
`integral_gateTailErr_sq_le`'s bound. -/
theorem gateTailErr_memLp_and_sq_le [NeZero N] {n word q B b K kb t : ℕ}
    (hG : GadgetParams word q B b l) (P : PolyMul (ZMod (2 ^ q)) N)
    (hK : K = 2 ^ kb) (hkb : 1 ≤ kb) (ht : kb * t ≤ q)
    (s : Fin N → ℕ) (hs : ∀ j, s j ≤ 1) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (combined : Tlwe (ZMod (2 ^ q)) n)
    (bk : Ω → Fin n → Trgsw (ZMod (2 ^ q)) N l) (E : Ω → Fin n → Fin (2 * l) → Fin N → ℤ)
    (E' : Ω → Fin N → Fin t → ℤ)
    (hbk : Measurable bk) (hEm : Measurable E) (hE'm : Measurable E') {V V' : ℝ}
    (hind : ∀ k, (fun ω => roundsBefore (bk ω) (E ω) k) ⟂ᵢ[μ] fun ω => E ω k)
    (hE0 : ∀ k r m, ∫ ω, (E ω k r m : ℝ) ∂μ = 0)
    (hEE : ∀ k r m r' m', (r, m) ≠ (r', m') → ∫ ω, (E ω k r m : ℝ) * E ω k r' m' ∂μ = 0)
    (hE2 : ∀ k r m, ∫ ω, (E ω k r m : ℝ) ^ 2 ∂μ ≤ V)
    (hEL : ∀ k r m, MemLp (fun ω => (E ω k r m : ℝ)) 2 μ)
    (hind' : (fun ω => (bk ω, E ω)) ⟂ᵢ[μ] E')
    (hE'0 : ∀ i j, ∫ ω, (E' ω i j : ℝ) ∂μ = 0)
    (hE'E : ∀ i j i' j', (i, j) ≠ (i', j') → ∫ ω, (E' ω i j : ℝ) * E' ω i' j' ∂μ = 0)
    (hE'2 : ∀ i j, ∫ ω, (E' ω i j : ℝ) ^ 2 ∂μ ≤ V')
    (hE'L : ∀ i j, MemLp (fun ω => (E' ω i j : ℝ)) 2 μ)
    (hρρ : ∀ k x y, x ≠ y → ∫ ω, (trlweDigitRound word q B b l (blindRotateDiff q P word B l
      (gateTestVector q) (gateAmount (N := N) word q combined) (bk ω) k) x : ℝ) *
        trlweDigitRound word q B b l (blindRotateDiff q P word B l (gateTestVector q)
          (gateAmount (N := N) word q combined) (bk ω) k) y ∂μ = 0)
    (hρe : ∀ (k : Fin n) x j, ∫ ω, (trlweDigitRound word q B b l (blindRotateDiff q P word B l
      (gateTestVector q) (gateAmount (N := N) word q combined) (bk ω) k) x : ℝ) *
        blindRotateErr q P word B b l (fun j => (s j : ℤ)) (gateTestVector q)
          (gateAmount (N := N) word q combined) z (bk ω) (E ω) k j ∂μ = 0)
    (hκκ : ∀ i i', i ≠ i' → ∫ ω, (gateKeySwitchRound q P word B l K kb t combined (bk ω) i : ℝ) *
      gateKeySwitchRound q P word B l K kb t combined (bk ω) i' ∂μ = 0)
    (hκe : ∀ i, ∫ ω, (gateKeySwitchRound q P word B l K kb t combined (bk ω) i : ℝ) *
      gateBootstrapErr q P word B b l word q (fun j => (s j : ℤ))
        (((torusOf q 1 4).val / 2 : ℕ) : ZMod (2 ^ q)) combined z (bk ω) (E ω) ∂μ = 0) :
    MemLp (fun ω => (gateTailErr q P word B b l K kb t s z combined (bk ω) (E ω) (E' ω) : ℝ))
      2 μ ∧
    ∫ ω, (gateTailErr q P word B b l K kb t s z combined (bk ω) (E ω) (E' ω) : ℝ) ^ 2 ∂μ ≤
      n * (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) + (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) +
        (N * t * (((K / 2 : ℕ) : ℝ) ^ 2 * V') + N * ((2 : ℝ) ^ (q - kb * t) / 2) ^ 2) := by
  obtain ⟨-, -, -, hq⟩ := id hG
  classical
  let c0 : ZMod (2 ^ q) := ((torusOf q 1 4).val / 2 : ℕ)
  let W : Ω → (Fin n → Trgsw (ZMod (2 ^ q)) N l) × (Fin n → Fin (2 * l) → Fin N → ℤ) :=
    fun ω => (bk ω, E ω)
  have hW : Measurable W := hbk.prodMk hEm
  let out := fun w : (Fin n → Trgsw (ZMod (2 ^ q)) N l) × (Fin n → Fin (2 * l) → Fin N → ℤ) =>
    gateBootstrap q P word B l word q (torusOf q 1 4) (gateTestVector q) combined w.1
  let bs := fun w : (Fin n → Trgsw (ZMod (2 ^ q)) N l) × (Fin n → Fin (2 * l) → Fin N → ℤ) =>
    (gateBootstrapErr q P word B b l word q (fun j => (s j : ℤ)) c0 combined z w.1 w.2 : ℝ)
  let κ := fun w : (Fin n → Trgsw (ZMod (2 ^ q)) N l) × (Fin n → Fin (2 * l) → Fin N → ℤ) =>
    fun i => gateKeySwitchRound q P word B l K kb t combined w.1 i
  let y := fun w => bs w + -∑ i, (s i : ℝ) * κ w i
  let c := fun (w : (Fin n → Trgsw (ZMod (2 ^ q)) N l) × (Fin n → Fin (2 * l) → Fin N → ℤ))
    (a : Fin N × Fin t) => -(keySwitchDigit word q K t
      (modSwitchTorusTorus word q q ((out w).a a.1).val) a.2 : ℝ)
  let Ef : Ω → Fin N × Fin t → ℤ := fun ω a => E' ω a.1 a.2
  have hEf : Measurable Ef := (measurable_of_countable
    (fun e : Fin N → Fin t → ℤ => fun a : Fin N × Fin t => e a.1 a.2)).comp hE'm
  have hindF : W ⟂ᵢ[μ] Ef := hind'.comp measurable_id (measurable_of_countable
    (fun e : Fin N → Fin t → ℤ => fun a : Fin N × Fin t => e a.1 a.2))
  have heq : ∀ ω, (gateTailErr q P word B b l K kb t s z combined (bk ω) (E ω) (E' ω) : ℝ) =
      y (W ω) + ∑ a, c (W ω) a * Ef ω (id a) := by
    intro ω
    simp only [gateTailErr, keySwitchNoise, keySwitchRound, y, bs, κ, c, Ef, out, W, c0,
      gateKeySwitchRound, gateTestVector, id, Fintype.sum_prod_type]
    push_cast
    simp only [Finset.sum_neg_distrib, neg_mul]
    ring
  -- the bootstrap's error
  have hbr := blindRotateErr_memLp_and_sq_le (μ := μ) hG P (fun j => (s j : ℤ))
    (fun j => by have := hs j; rw [abs_le]; constructor <;> omega)
    (gateTestVector q) (gateAmount (N := N) word q combined) z hz bk E hbk hEm hind hE0 hEE hE2 hEL
    hρρ hρe n le_rfl ⟨0, NeZero.pos N⟩
  have hbsω : ∀ ω, bs (W ω) = (blindRotateErr q P word B b l (fun j => (s j : ℤ))
      (gateTestVector q) (gateAmount (N := N) word q combined) z (bk ω) (E ω) n
        ⟨0, NeZero.pos N⟩ : ℝ) :=
    fun ω => rfl
  obtain ⟨hbsL, hbs2⟩ := hbr
  -- the key switch's rounding
  let ε' : ℝ := (2 : ℝ) ^ (q - kb * t) / 2
  have hκε : ∀ w i, |(κ w i : ℝ)| ≤ ε' := fun w i => by
    have h := keySwitchDigitRound_abs ⟨hK, hkb, ht, hq⟩
      (modSwitchTorusTorus word q q ((out w).a i).val)
    have h' : (2 : ℝ) * |(κ w i : ℝ)| ≤ (2 : ℝ) ^ (q - kb * t) := by exact_mod_cast h
    simp only [ε']; linarith
  have hκL : ∀ i, MemLp (fun ω => (κ (W ω) i : ℝ)) 2 μ := fun i => memLp_of_abs_le
    ((measurable_of_countable (fun w => (κ w i : ℝ))).comp hW).aestronglyMeasurable
      (fun ω => hκε (W ω) i) 2
  have hsκL : ∀ i, MemLp (fun ω => -((s i : ℝ) * κ (W ω) i)) 2 μ := fun i =>
    ((hκL i).const_mul _).neg
  have hyL : MemLp (fun ω => y (W ω)) 2 μ := by
    have : (fun ω => y (W ω)) = fun ω => bs (W ω) + ∑ i, -((s i : ℝ) * κ (W ω) i) := by
      funext ω; simp only [y, Finset.sum_neg_distrib]
    rw [this]
    exact (hbsL : MemLp (fun ω => bs (W ω)) 2 μ).add (memLp_finsetSum _ fun i _ => hsκL i)
  have hcb : ∀ w a, |c w a| ≤ ((K / 2 : ℕ) : ℝ) := fun w a => by
    have h := keySwitchDigit_abs_le ⟨hK, hkb, ht, hq⟩
      (modSwitchTorusTorus word q q ((out w).a a.1).val) a.2
    change |-((keySwitchDigit word q K t (modSwitchTorusTorus word q q ((out w).a a.1).val)
      a.2 : ℤ) : ℝ)| ≤ _
    rw [abs_neg, ← Int.cast_abs]
    have h' : ((|keySwitchDigit word q K t (modSwitchTorusTorus word q q ((out w).a a.1).val)
      a.2| : ℤ) : ℝ) ≤ (((K / 2 : ℕ) : ℤ) : ℝ) := Int.cast_le.mpr h
    rwa [Int.cast_natCast] at h'
  have hcore := integral_sq_add_noise_le (μ := μ) hW hEf hindF (V := V') (D := ((K / 2 : ℕ) : ℝ))
    (fun a => hE'0 a.1 a.2) (fun a a' haa => hE'E a.1 a.2 a'.1 a'.2 haa)
    (fun a => hE'2 a.1 a.2) (fun a => hE'L a.1 a.2) id Function.injective_id y hyL c hcb
  have hy2 : ∫ ω, y (W ω) ^ 2 ∂μ ≤
      n * (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) + (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) +
        N * ε' ^ 2 := by
    have e : (fun ω => y (W ω) ^ 2) =
        fun ω => (bs (W ω) + ∑ i, -((s i : ℝ) * κ (W ω) i)) ^ 2 := by
      funext ω; simp only [y, Finset.sum_neg_distrib]
    have hbsL' : MemLp (fun ω => bs (W ω)) 2 μ := hbsL
    rw [e, integral_sq_add_of_integral_mul_eq_zero hbsL' (memLp_finsetSum _ fun i _ => hsκL i),
      integral_sq_sum_of_uncorrelated _ _ hsκL]
    · have h2 : ∑ i, ∫ ω, (-((s i : ℝ) * κ (W ω) i)) ^ 2 ∂μ ≤ ∑ _i : Fin N, ε' ^ 2 := by
        refine Finset.sum_le_sum fun i _ => integral_sq_le_of_abs_le fun ω => ?_
        rw [abs_neg, abs_mul]
        have hs1 : |(s i : ℝ)| ≤ 1 := by
          rw [Nat.abs_cast]; exact_mod_cast hs i
        calc |(s i : ℝ)| * |(κ (W ω) i : ℝ)| ≤ 1 * ε' :=
              mul_le_mul hs1 (hκε _ i) (abs_nonneg _) zero_le_one
          _ = ε' := one_mul ε'
      simp only [Finset.sum_const, Finset.card_univ, Fintype.card_fin, nsmul_eq_mul] at h2
      have hbs2' : ∫ ω, bs (W ω) ^ 2 ∂μ ≤ n * (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) +
          (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) := hbs2
      linarith
    · intro i _ i' _ hii
      rw [show (fun ω => -((s i : ℝ) * κ (W ω) i) * -((s i' : ℝ) * κ (W ω) i')) =
        fun ω => ((s i : ℝ) * s i') * ((κ (W ω) i : ℝ) * κ (W ω) i') by funext ω; ring,
        integral_const_mul]
      have := hκκ i i' hii
      simp only [κ, W] at this ⊢
      rw [this, mul_zero]
    · simp only [Finset.mul_sum]
      rw [integral_finsetSum (f := fun i ω => bs (W ω) * -((s i : ℝ) * κ (W ω) i)) _
        fun i _ => (hbsL'.integrable_mul (hsκL i) :
          Integrable (fun ω => bs (W ω) * -((s i : ℝ) * κ (W ω) i)) μ)]
      refine Finset.sum_eq_zero fun i _ => ?_
      rw [show (fun ω => bs (W ω) * -((s i : ℝ) * κ (W ω) i)) =
        fun ω => -(s i : ℝ) * ((κ (W ω) i : ℝ) * bs (W ω)) by funext ω; ring,
        integral_const_mul]
      have := hκe i
      simp only [κ, W, bs] at this ⊢
      rw [this, mul_zero]
  have hcm : ∀ a, MemLp (fun ω => c (W ω) a) ⊤ μ := fun a =>
    memLp_top_of_bound ((measurable_of_countable (fun w => c w a)).comp hW).aestronglyMeasurable
      _ (Filter.Eventually.of_forall fun ω => by simpa [Real.norm_eq_abs] using hcb (W ω) a)
  refine ⟨?_, ?_⟩
  · rw [show (fun ω => (gateTailErr q P word B b l K kb t s z combined (bk ω) (E ω) (E' ω) : ℝ))
      = fun ω => y (W ω) + ∑ a, c (W ω) a * Ef ω (id a) from funext heq]
    exact hyL.add (memLp_finsetSum _ fun a _ => (hcm a).mul (hE'L a.1 a.2))
  rw [show (fun ω => (gateTailErr q P word B b l K kb t s z combined (bk ω) (E ω) (E' ω) : ℝ) ^ 2)
    = fun ω => (y (W ω) + ∑ a, c (W ω) a * Ef ω (id a)) ^ 2 from funext fun ω => by rw [heq ω]]
  have hcard : (Fintype.card (Fin N × Fin t) : ℝ) = N * t := by
    push_cast [Fintype.card_prod, Fintype.card_fin]; ring
  rw [hcard] at hcore
  simp only [ε'] at hy2
  linarith [hcore, hy2]

end GateTail

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: steps of `Variance/Soundness.lean`

The results of `Variance/Soundness.lean` are proved from these, in units of
`2^-q`. A review reads those instead; Lean checks these.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `gate_bootstrap_input_variance`: a gate's sum `c` of its inputs, of errors
`a1 * e1 + a2 * e2`, rounded by `GateBootstrap` to multiples of `1 / (2N)`,
`2N = 2^m` narrower than the Torus (`m < q`). With `e1` and `e2` of second
moment at most `v1` and `v2` and uncorrelated, and `c`'s rounding errors `ρ`
uncorrelated with each other, `e1` and `e2` (the Independence Heuristic), the
error `GateBootstrap` rotates by has second moment at most
`a1^2 v1 + a2^2 v2 + (1 + n) ε^2`, `ε = 2^(q - m) / 2`. -/
theorem integral_gateInput_sq_le [IsProbabilityMeasure μ] {n N word q m : ℕ} (hq : q ≤ word)
    (hw : word ≤ 64) (hM : 2 * N = 2 ^ m) (hmq : m < q) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (c : Ω → Tlwe (ZMod (2 ^ q)) n) (hcm : Measurable c) (a1 a2 : ℤ) (e1 e2 : Ω → ℤ)
    (he1L : MemLp (fun ω => (e1 ω : ℝ)) 2 μ) (he2L : MemLp (fun ω => (e2 ω : ℝ)) 2 μ)
    {v1 v2 : ℝ} (hv1 : ∫ ω, (e1 ω : ℝ) ^ 2 ∂μ ≤ v1) (hv2 : ∫ ω, (e2 ω : ℝ) ^ 2 ∂μ ≤ v2)
    (he12 : ∫ ω, (e1 ω : ℝ) * e2 ω ∂μ = 0)
    (ρ : Ω → Option (Fin n) → ℤ) (hρ : ∀ ω, ρ ω = gateInputRound word q N m (c ω))
    (hρρ : ∀ x y, x ≠ y → ∫ ω, (ρ ω x : ℝ) * ρ ω y ∂μ = 0)
    (hρe1 : ∀ x, ∫ ω, (ρ ω x : ℝ) * e1 ω ∂μ = 0) (hρe2 : ∀ x, ∫ ω, (ρ ω x : ℝ) * e2 ω ∂μ = 0) :
    ∫ ω, ((a1 * e1 ω + a2 * e2 ω + gateBootstrapRound (N := N) word q m (c ω) z : ℤ) : ℝ) ^ 2
      ∂μ ≤ (a1 : ℝ) ^ 2 * v1 + (a2 : ℝ) ^ 2 * v2 + (1 + n) * ((2 : ℝ) ^ (q - m) / 2) ^ 2 :=
  (gateInput_memLp_and_sq_le hq hw hM hmq z hz c hcm a1 a2 e1 e2 he1L he2L hv1 hv2 he12 ρ hρ hρρ
    hρe1 hρe2).2


section GateOutput

variable {N l : ℕ} [IsProbabilityMeasure μ]

/-- A gate's error `gateTailErr`, the keys' noise `E` and `E'` random: with
`bk`, `E` as in `integral_blindRotateErr_sq_le` for the test vector and
`amount` `gateTail` uses, the TRLWE secret `s` the LWE secret the key switch
reads (`s j ≤ 1`), and

* `hind'`: the key-switching key's noise `E'` independent of `bk` and `E`,
* `hE'0`, `hE'E`, `hE'2`: its coefficients mean `0`, pairwise uncorrelated, of
  second moment at most `V'`,
* `hκκ`, `hκe` (the Independence Heuristic): the key switch's rounding errors
  pairwise uncorrelated and uncorrelated with `GateBootstrap`'s error,

its second moment is at most BlindRotate's bound plus
`N * t * (K / 2)^2 * V' + N * ε'^2`, `ε' = 2^(q - kb * t) / 2`:
`gate_output_variance`, `KeySwitch`'s `mod_switch` adding nothing on one torus.
`ksk` does not appear: the error does not depend on it. -/
theorem integral_gateTailErr_sq_le [NeZero N] {n word q B b K kb t : ℕ}
    (hG : GadgetParams word q B b l) (P : PolyMul (ZMod (2 ^ q)) N)
    (hK : K = 2 ^ kb) (hkb : 1 ≤ kb) (ht : kb * t ≤ q)
    (s : Fin N → ℕ) (hs : ∀ j, s j ≤ 1) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (combined : Tlwe (ZMod (2 ^ q)) n)
    (bk : Ω → Fin n → Trgsw (ZMod (2 ^ q)) N l) (E : Ω → Fin n → Fin (2 * l) → Fin N → ℤ)
    (E' : Ω → Fin N → Fin t → ℤ)
    (hbk : Measurable bk) (hEm : Measurable E) (hE'm : Measurable E') {V V' : ℝ}
    (hind : ∀ k, (fun ω => roundsBefore (bk ω) (E ω) k) ⟂ᵢ[μ] fun ω => E ω k)
    (hE0 : ∀ k r m, ∫ ω, (E ω k r m : ℝ) ∂μ = 0)
    (hEE : ∀ k r m r' m', (r, m) ≠ (r', m') → ∫ ω, (E ω k r m : ℝ) * E ω k r' m' ∂μ = 0)
    (hE2 : ∀ k r m, ∫ ω, (E ω k r m : ℝ) ^ 2 ∂μ ≤ V)
    (hEL : ∀ k r m, MemLp (fun ω => (E ω k r m : ℝ)) 2 μ)
    (hind' : (fun ω => (bk ω, E ω)) ⟂ᵢ[μ] E')
    (hE'0 : ∀ i j, ∫ ω, (E' ω i j : ℝ) ∂μ = 0)
    (hE'E : ∀ i j i' j', (i, j) ≠ (i', j') → ∫ ω, (E' ω i j : ℝ) * E' ω i' j' ∂μ = 0)
    (hE'2 : ∀ i j, ∫ ω, (E' ω i j : ℝ) ^ 2 ∂μ ≤ V')
    (hE'L : ∀ i j, MemLp (fun ω => (E' ω i j : ℝ)) 2 μ)
    (hρρ : ∀ k x y, x ≠ y → ∫ ω, (trlweDigitRound word q B b l (blindRotateDiff q P word B l
      (gateTestVector q) (gateAmount (N := N) word q combined) (bk ω) k) x : ℝ) *
        trlweDigitRound word q B b l (blindRotateDiff q P word B l (gateTestVector q)
          (gateAmount (N := N) word q combined) (bk ω) k) y ∂μ = 0)
    (hρe : ∀ (k : Fin n) x j, ∫ ω, (trlweDigitRound word q B b l (blindRotateDiff q P word B l
      (gateTestVector q) (gateAmount (N := N) word q combined) (bk ω) k) x : ℝ) *
        blindRotateErr q P word B b l (fun j => (s j : ℤ)) (gateTestVector q)
          (gateAmount (N := N) word q combined) z (bk ω) (E ω) k j ∂μ = 0)
    (hκκ : ∀ i i', i ≠ i' → ∫ ω, (gateKeySwitchRound q P word B l K kb t combined (bk ω) i : ℝ) *
      gateKeySwitchRound q P word B l K kb t combined (bk ω) i' ∂μ = 0)
    (hκe : ∀ i, ∫ ω, (gateKeySwitchRound q P word B l K kb t combined (bk ω) i : ℝ) *
      gateBootstrapErr q P word B b l word q (fun j => (s j : ℤ))
        (((torusOf q 1 4).val / 2 : ℕ) : ZMod (2 ^ q)) combined z (bk ω) (E ω) ∂μ = 0) :
    ∫ ω, (gateTailErr q P word B b l K kb t s z combined (bk ω) (E ω) (E' ω) : ℝ) ^ 2 ∂μ ≤
      n * (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) + (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) +
        (N * t * (((K / 2 : ℕ) : ℝ) ^ 2 * V') + N * ((2 : ℝ) ^ (q - kb * t) / 2) ^ 2) := by
  exact (gateTailErr_memLp_and_sq_le hG P hK hkb ht s hs z hz combined bk E E' hbk hEm hE'm hind
      hE0 hEE hE2 hEL hind' hE'0 hE'E hE'2 hE'L hρρ hρe hκκ hκe).2

end GateOutput

end Torqus
