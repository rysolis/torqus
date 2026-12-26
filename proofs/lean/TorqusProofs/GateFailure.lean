/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Variance

/-!
# The failure probability of a gate

What `gate_bootstrap_input_variance` and `gate_log2_failure_probability`
(`include/tfhe/utility/analysis/variance_noise.hpp`) compute. A gate adds its
inputs as `a1 * c1 + a2 * c2` plus a constant, and `GateBootstrap` rounds the
sum's coefficients to multiples of `1 / (2N)`. With the inputs' errors `e1` and
`e2` of second moment at most `v1` and `v2`, the error `GateBootstrap` rotates
by has second moment at most `a1^2 v1 + a2^2 v2 + (1 + n) ε^2`,
`ε = 2^(q - m) / 2` and `2N = 2^m`. The gate's output fails to be its bit plus
`gateTailErr` only if that error reaches the margin, `1/8` (`1/4` for `HomXor`);
by Chebyshev's inequality, with probability at most the second moment over the
margin squared. Errors are integers, in units of `2^-q`.

That `e1` and `e2` are uncorrelated, and that the rounding errors are
uncorrelated with each other and with `e1` and `e2`, are hypotheses: the inputs
are earlier gates' outputs, and the rounding errors are determined by them (the
Independence Heuristic, as in `Variance.lean`). The rounding errors' second
moments need no hypothesis: each is at most `ε^2`. C++ goes on to read the
probability off a Gaussian (`erfc`); that is not proved here.
-/

@[expose] public section

namespace Torqus

open MeasureTheory ProbabilityTheory

variable {Ω : Type*} [MeasurableSpace Ω] {μ : Measure Ω}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: what the results mention

Not C++ code: the rounding errors the hypotheses name.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

section Instances

variable {R : Type*} {n : ℕ}

/-- The discrete σ-algebra on the type `Tlwe R n`: every subset is measurable. -/
instance : MeasurableSpace (Tlwe R n) := ⊤

instance : MeasurableSingletonClass (Tlwe R n) := ⟨fun _ => MeasurableSpace.measurableSet_top⟩

instance [Countable R] : Countable (Tlwe R n) :=
  Function.Injective.countable (f := fun c : Tlwe R n => (c.a, c.b))
    (by rintro ⟨a, b⟩ ⟨a', b'⟩ h; simp only [Prod.mk.injEq] at h; rw [h.1, h.2])

end Instances

/-- `mod_switch<2N>`'s rounding error, `2N = 2^m`, at each coefficient of the
TLWE `GateBootstrap` takes: `b()` at `none`, `a()[i]` at `some i`.
`gateBootstrapRound` is `none`'s minus `z i` times `some i`'s. -/
def gateInputRound {n : ℕ} (word q N m : ℕ) (c : Tlwe (ZMod (2 ^ q)) n) :
    Option (Fin n) → ℤ
  | none => modSwitchTorusRound word q (2 * N) m c.b.val
  | some i => modSwitchTorusRound word q (2 * N) m (c.a i).val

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
private theorem gateInput_sq_aux {N word q m : ℕ} (hq : q ≤ word) (hw : word ≤ 64)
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

/-- Chebyshev's inequality on an integer error `Y`: `k * |Y| < 2^q` fails with
probability at most `E[Y^2] / (2^q / k)^2`. -/
private theorem measureReal_margin_le {q : ℕ} {Y : Ω → ℤ} (hY : MemLp (fun ω => (Y ω : ℝ)) 2 μ)
    {V : ℝ} (hV : ∫ ω, (Y ω : ℝ) ^ 2 ∂μ ≤ V) (k : ℕ) (hk : 0 < k) (S : Set Ω)
    (hS : ∀ ω ∈ S, ¬ (k * |Y ω| < 2 ^ q)) :
    μ.real S ≤ V / ((2 : ℝ) ^ q / k) ^ 2 := by
  have hk' : (0 : ℝ) < k := by exact_mod_cast hk
  have hc : (0 : ℝ) < ((2 : ℝ) ^ q / k) ^ 2 := by positivity
  have hsub : S ⊆ {ω | ((2 : ℝ) ^ q / k) ^ 2 ≤ (Y ω : ℝ) ^ 2} := fun ω hω => by
    have h := not_lt.mp (hS ω hω)
    have h' : (2 : ℝ) ^ q ≤ k * |(Y ω : ℝ)| := by
      rw [← Int.cast_abs]; exact_mod_cast h
    have h'' : (2 : ℝ) ^ q / k ≤ |(Y ω : ℝ)| := by
      rw [div_le_iff₀ hk']; linarith
    change ((2 : ℝ) ^ q / k) ^ 2 ≤ (Y ω : ℝ) ^ 2
    rw [← sq_abs (Y ω : ℝ)]
    exact pow_le_pow_left₀ (by positivity) h'' 2
  have hM := mul_meas_ge_le_integral_of_nonneg (μ := μ)
    (Filter.Eventually.of_forall fun ω => sq_nonneg ((Y ω : ℝ))) hY.integrable_sq
    (((2 : ℝ) ^ q / k) ^ 2)
  rw [le_div_iff₀ hc]
  calc μ.real S * ((2 : ℝ) ^ q / k) ^ 2
      ≤ μ.real {ω | ((2 : ℝ) ^ q / k) ^ 2 ≤ (Y ω : ℝ) ^ 2} * ((2 : ℝ) ^ q / k) ^ 2 :=
        mul_le_mul_of_nonneg_right (measureReal_mono hsub) hc.le
    _ ≤ V := by linarith

end Proofs

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results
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
  (gateInput_sq_aux hq hw hM hmq z hz c hcm a1 a2 e1 e2 he1L he2L hv1 hv2 he12 ρ hρ hρρ hρe1
    hρe2).2

/-- `gate_log2_failure_probability` for `HomAnd`, by Chebyshev's inequality in
place of the Gaussian: with the keys of `GateKeysWith`, inputs of phase
`x1 / 4 + e1` and `x2 / 4 + e2`, and the hypotheses of
`integral_gateInput_sq_le` on `e1`, `e2` and the rounding errors `ρ` of
`c1 + c2 - 1/8`, `HomAnd`'s output has phase `(x1 && x2) / 4` plus `gateTailErr`
except with probability at most the second moment of the error over the
margin `1/8` squared. -/
theorem measureReal_homAnd_fail_le [NeZero N] [IsProbabilityMeasure μ] {n l word q B b K kb t m : ℕ}
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (hw : word ≤ 64)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < q)
    (s : Fin N → ℕ) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Ω → Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (ksk : Ω → Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (E : Ω → Fin n → Fin (2 * l) → Fin N → ℤ) (E' : Ω → Fin N → Fin t → ℤ)
    (hkeys : ∀ ω, GateKeysWith q b kb t s z (bk ω) (ksk ω) (E ω) (E' ω))
    (c1 c2 : Ω → Tlwe (ZMod (2 ^ q)) n) (hc1m : Measurable c1) (hc2m : Measurable c2)
    (x1 x2 : Bool) (e1 e2 : Ω → ℤ)
    (hc1 : ∀ ω, tlwePhase (fun i => (z i : ZMod (2 ^ q))) (c1 ω) =
      ((x1.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e1 ω : ZMod (2 ^ q)))
    (hc2 : ∀ ω, tlwePhase (fun i => (z i : ZMod (2 ^ q))) (c2 ω) =
      ((x2.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e2 ω : ZMod (2 ^ q)))
    (he1L : MemLp (fun ω => (e1 ω : ℝ)) 2 μ) (he2L : MemLp (fun ω => (e2 ω : ℝ)) 2 μ)
    {v1 v2 : ℝ} (hv1 : ∫ ω, (e1 ω : ℝ) ^ 2 ∂μ ≤ v1) (hv2 : ∫ ω, (e2 ω : ℝ) ^ 2 ∂μ ≤ v2)
    (he12 : ∫ ω, (e1 ω : ℝ) * e2 ω ∂μ = 0)
    (ρ : Ω → Option (Fin n) → ℤ)
    (hρ : ∀ ω, ρ ω = gateInputRound word q N m
      (tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd (c1 ω) (c2 ω))))
    (hρρ : ∀ x y, x ≠ y → ∫ ω, (ρ ω x : ℝ) * ρ ω y ∂μ = 0)
    (hρe1 : ∀ x, ∫ ω, (ρ ω x : ℝ) * e1 ω ∂μ = 0) (hρe2 : ∀ x, ∫ ω, (ρ ω x : ℝ) * e2 ω ∂μ = 0) :
    μ.real {ω | tlwePhase (fun i => (z i : ZMod (2 ^ q)))
        (homAnd q P word B l K t (c1 ω) (c2 ω) (bk ω) (ksk ω)) ≠
      (((x1 && x2).toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) +
        (gateTailErr q P word B b l K kb t s z
          (tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd (c1 ω) (c2 ω)))
          (bk ω) (E ω) (E' ω) : ZMod (2 ^ q))} ≤
      (v1 + v2 + (1 + n) * ((2 : ℝ) ^ (q - m) / 2) ^ 2) / ((2 : ℝ) ^ q / 8) ^ 2 := by
  obtain ⟨hL, hV⟩ := gateInput_sq_aux hq hw hM hmq z hz
    (fun ω => tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd (c1 ω) (c2 ω)))
    ((measurable_of_countable (fun p : Tlwe (ZMod (2 ^ q)) n × Tlwe (ZMod (2 ^ q)) n =>
      tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd p.1 p.2))).comp (hc1m.prodMk hc2m))
    (1) (1) e1 e2 he1L he2L hv1 hv2 he12 ρ hρ hρρ hρe1 hρe2
  refine le_of_le_of_eq (measureReal_margin_le (q := q) hL hV 8 (by norm_num) _ ?_) ?_
  swap
  · push_cast; ring
  intro ω hω hmar
  exact hω <| tlwePhase_homAnd_err hB hb hl hq hw P hP hM hm hmq s z hz (bk ω) (ksk ω) (E ω) (E' ω)
    (hkeys ω) (c1 ω) (c2 ω) x1 x2 (e1 ω) (e2 ω) (hc1 ω) (hc2 ω)
    (by simpa [sub_eq_add_neg] using hmar)

/-- `gate_log2_failure_probability` for `HomOr`, by Chebyshev's inequality in
place of the Gaussian: with the keys of `GateKeysWith`, inputs of phase
`x1 / 4 + e1` and `x2 / 4 + e2`, and the hypotheses of
`integral_gateInput_sq_le` on `e1`, `e2` and the rounding errors `ρ` of
`c1 + c2 + 1/8`, `HomOr`'s output has phase `(x1 || x2) / 4` plus `gateTailErr`
except with probability at most the second moment of the error over the
margin `1/8` squared. -/
theorem measureReal_homOr_fail_le [NeZero N] [IsProbabilityMeasure μ] {n l word q B b K kb t m : ℕ}
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (hw : word ≤ 64)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < q)
    (s : Fin N → ℕ) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Ω → Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (ksk : Ω → Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (E : Ω → Fin n → Fin (2 * l) → Fin N → ℤ) (E' : Ω → Fin N → Fin t → ℤ)
    (hkeys : ∀ ω, GateKeysWith q b kb t s z (bk ω) (ksk ω) (E ω) (E' ω))
    (c1 c2 : Ω → Tlwe (ZMod (2 ^ q)) n) (hc1m : Measurable c1) (hc2m : Measurable c2)
    (x1 x2 : Bool) (e1 e2 : Ω → ℤ)
    (hc1 : ∀ ω, tlwePhase (fun i => (z i : ZMod (2 ^ q))) (c1 ω) =
      ((x1.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e1 ω : ZMod (2 ^ q)))
    (hc2 : ∀ ω, tlwePhase (fun i => (z i : ZMod (2 ^ q))) (c2 ω) =
      ((x2.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e2 ω : ZMod (2 ^ q)))
    (he1L : MemLp (fun ω => (e1 ω : ℝ)) 2 μ) (he2L : MemLp (fun ω => (e2 ω : ℝ)) 2 μ)
    {v1 v2 : ℝ} (hv1 : ∫ ω, (e1 ω : ℝ) ^ 2 ∂μ ≤ v1) (hv2 : ∫ ω, (e2 ω : ℝ) ^ 2 ∂μ ≤ v2)
    (he12 : ∫ ω, (e1 ω : ℝ) * e2 ω ∂μ = 0)
    (ρ : Ω → Option (Fin n) → ℤ)
    (hρ : ∀ ω, ρ ω = gateInputRound word q N m
      (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd (c1 ω) (c2 ω))))
    (hρρ : ∀ x y, x ≠ y → ∫ ω, (ρ ω x : ℝ) * ρ ω y ∂μ = 0)
    (hρe1 : ∀ x, ∫ ω, (ρ ω x : ℝ) * e1 ω ∂μ = 0) (hρe2 : ∀ x, ∫ ω, (ρ ω x : ℝ) * e2 ω ∂μ = 0) :
    μ.real {ω | tlwePhase (fun i => (z i : ZMod (2 ^ q)))
        (homOr q P word B l K t (c1 ω) (c2 ω) (bk ω) (ksk ω)) ≠
      (((x1 || x2).toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) +
        (gateTailErr q P word B b l K kb t s z
          (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd (c1 ω) (c2 ω)))
          (bk ω) (E ω) (E' ω) : ZMod (2 ^ q))} ≤
      (v1 + v2 + (1 + n) * ((2 : ℝ) ^ (q - m) / 2) ^ 2) / ((2 : ℝ) ^ q / 8) ^ 2 := by
  obtain ⟨hL, hV⟩ := gateInput_sq_aux hq hw hM hmq z hz
    (fun ω => tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd (c1 ω) (c2 ω)))
    ((measurable_of_countable (fun p : Tlwe (ZMod (2 ^ q)) n × Tlwe (ZMod (2 ^ q)) n =>
      tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd p.1 p.2))).comp (hc1m.prodMk hc2m))
    (1) (1) e1 e2 he1L he2L hv1 hv2 he12 ρ hρ hρρ hρe1 hρe2
  refine le_of_le_of_eq (measureReal_margin_le (q := q) hL hV 8 (by norm_num) _ ?_) ?_
  swap
  · push_cast; ring
  intro ω hω hmar
  exact hω <| tlwePhase_homOr_err hB hb hl hq hw P hP hM hm hmq s z hz (bk ω) (ksk ω) (E ω) (E' ω)
    (hkeys ω) (c1 ω) (c2 ω) x1 x2 (e1 ω) (e2 ω) (hc1 ω) (hc2 ω)
    (by simpa [sub_eq_add_neg] using hmar)

/-- `gate_log2_failure_probability` for `HomAndNot`, by Chebyshev's inequality in
place of the Gaussian: with the keys of `GateKeysWith`, inputs of phase
`x1 / 4 + e1` and `x2 / 4 + e2`, and the hypotheses of
`integral_gateInput_sq_le` on `e1`, `e2` and the rounding errors `ρ` of
`c1 - c2 + 1/8`, `HomAndNot`'s output has phase `(x1 && !x2) / 4` plus `gateTailErr`
except with probability at most the second moment of the error over the
margin `1/8` squared. -/
theorem measureReal_homAndNot_fail_le [NeZero N] [IsProbabilityMeasure μ]
    {n l word q B b K kb t m : ℕ}
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (hw : word ≤ 64)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < q)
    (s : Fin N → ℕ) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Ω → Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (ksk : Ω → Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (E : Ω → Fin n → Fin (2 * l) → Fin N → ℤ) (E' : Ω → Fin N → Fin t → ℤ)
    (hkeys : ∀ ω, GateKeysWith q b kb t s z (bk ω) (ksk ω) (E ω) (E' ω))
    (c1 c2 : Ω → Tlwe (ZMod (2 ^ q)) n) (hc1m : Measurable c1) (hc2m : Measurable c2)
    (x1 x2 : Bool) (e1 e2 : Ω → ℤ)
    (hc1 : ∀ ω, tlwePhase (fun i => (z i : ZMod (2 ^ q))) (c1 ω) =
      ((x1.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e1 ω : ZMod (2 ^ q)))
    (hc2 : ∀ ω, tlwePhase (fun i => (z i : ZMod (2 ^ q))) (c2 ω) =
      ((x2.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e2 ω : ZMod (2 ^ q)))
    (he1L : MemLp (fun ω => (e1 ω : ℝ)) 2 μ) (he2L : MemLp (fun ω => (e2 ω : ℝ)) 2 μ)
    {v1 v2 : ℝ} (hv1 : ∫ ω, (e1 ω : ℝ) ^ 2 ∂μ ≤ v1) (hv2 : ∫ ω, (e2 ω : ℝ) ^ 2 ∂μ ≤ v2)
    (he12 : ∫ ω, (e1 ω : ℝ) * e2 ω ∂μ = 0)
    (ρ : Ω → Option (Fin n) → ℤ)
    (hρ : ∀ ω, ρ ω = gateInputRound word q N m
      (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub (c1 ω) (c2 ω))))
    (hρρ : ∀ x y, x ≠ y → ∫ ω, (ρ ω x : ℝ) * ρ ω y ∂μ = 0)
    (hρe1 : ∀ x, ∫ ω, (ρ ω x : ℝ) * e1 ω ∂μ = 0) (hρe2 : ∀ x, ∫ ω, (ρ ω x : ℝ) * e2 ω ∂μ = 0) :
    μ.real {ω | tlwePhase (fun i => (z i : ZMod (2 ^ q)))
        (homAndNot q P word B l K t (c1 ω) (c2 ω) (bk ω) (ksk ω)) ≠
      (((x1 && !x2).toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) +
        (gateTailErr q P word B b l K kb t s z
          (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub (c1 ω) (c2 ω)))
          (bk ω) (E ω) (E' ω) : ZMod (2 ^ q))} ≤
      (v1 + v2 + (1 + n) * ((2 : ℝ) ^ (q - m) / 2) ^ 2) / ((2 : ℝ) ^ q / 8) ^ 2 := by
  obtain ⟨hL, hV⟩ := gateInput_sq_aux hq hw hM hmq z hz
    (fun ω => tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub (c1 ω) (c2 ω)))
    ((measurable_of_countable (fun p : Tlwe (ZMod (2 ^ q)) n × Tlwe (ZMod (2 ^ q)) n =>
      tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub p.1 p.2))).comp (hc1m.prodMk hc2m))
    (1) (-1) e1 e2 he1L he2L hv1 hv2 he12 ρ hρ hρρ hρe1 hρe2
  refine le_of_le_of_eq (measureReal_margin_le (q := q) hL hV 8 (by norm_num) _ ?_) ?_
  swap
  · push_cast; ring
  intro ω hω hmar
  exact hω <| tlwePhase_homAndNot_err hB hb hl hq hw P hP hM hm hmq s z hz (bk ω) (ksk ω) (E ω)
    (E' ω) (hkeys ω) (c1 ω) (c2 ω) x1 x2 (e1 ω) (e2 ω) (hc1 ω) (hc2 ω)
    (by simpa [sub_eq_add_neg] using hmar)

/-- `gate_log2_failure_probability` for `HomXor`, by Chebyshev's inequality in
place of the Gaussian: with the keys of `GateKeysWith`, inputs of phase
`x1 / 4 + e1` and `x2 / 4 + e2`, and the hypotheses of
`integral_gateInput_sq_le` on `e1`, `e2` and the rounding errors `ρ` of
`(c1 + c2) + (c1 + c2)`, `HomXor`'s output has phase `(x1 ^^ x2) / 4` plus `gateTailErr`
except with probability at most the second moment of the error over the
margin `1/4` squared. -/
theorem measureReal_homXor_fail_le [NeZero N] [IsProbabilityMeasure μ] {n l word q B b K kb t m : ℕ}
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (hw : word ≤ 64)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < q)
    (s : Fin N → ℕ) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Ω → Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (ksk : Ω → Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (E : Ω → Fin n → Fin (2 * l) → Fin N → ℤ) (E' : Ω → Fin N → Fin t → ℤ)
    (hkeys : ∀ ω, GateKeysWith q b kb t s z (bk ω) (ksk ω) (E ω) (E' ω))
    (c1 c2 : Ω → Tlwe (ZMod (2 ^ q)) n) (hc1m : Measurable c1) (hc2m : Measurable c2)
    (x1 x2 : Bool) (e1 e2 : Ω → ℤ)
    (hc1 : ∀ ω, tlwePhase (fun i => (z i : ZMod (2 ^ q))) (c1 ω) =
      ((x1.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e1 ω : ZMod (2 ^ q)))
    (hc2 : ∀ ω, tlwePhase (fun i => (z i : ZMod (2 ^ q))) (c2 ω) =
      ((x2.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e2 ω : ZMod (2 ^ q)))
    (he1L : MemLp (fun ω => (e1 ω : ℝ)) 2 μ) (he2L : MemLp (fun ω => (e2 ω : ℝ)) 2 μ)
    {v1 v2 : ℝ} (hv1 : ∫ ω, (e1 ω : ℝ) ^ 2 ∂μ ≤ v1) (hv2 : ∫ ω, (e2 ω : ℝ) ^ 2 ∂μ ≤ v2)
    (he12 : ∫ ω, (e1 ω : ℝ) * e2 ω ∂μ = 0)
    (ρ : Ω → Option (Fin n) → ℤ)
    (hρ : ∀ ω, ρ ω = gateInputRound word q N m
      (tlweAdd (tlweAdd (c1 ω) (c2 ω)) (tlweAdd (c1 ω) (c2 ω))))
    (hρρ : ∀ x y, x ≠ y → ∫ ω, (ρ ω x : ℝ) * ρ ω y ∂μ = 0)
    (hρe1 : ∀ x, ∫ ω, (ρ ω x : ℝ) * e1 ω ∂μ = 0) (hρe2 : ∀ x, ∫ ω, (ρ ω x : ℝ) * e2 ω ∂μ = 0) :
    μ.real {ω | tlwePhase (fun i => (z i : ZMod (2 ^ q)))
        (homXor q P word B l K t (c1 ω) (c2 ω) (bk ω) (ksk ω)) ≠
      (((x1 ^^ x2).toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) +
        (gateTailErr q P word B b l K kb t s z
          (tlweAdd (tlweAdd (c1 ω) (c2 ω)) (tlweAdd (c1 ω) (c2 ω)))
          (bk ω) (E ω) (E' ω) : ZMod (2 ^ q))} ≤
      (4 * v1 + 4 * v2 + (1 + n) * ((2 : ℝ) ^ (q - m) / 2) ^ 2) / ((2 : ℝ) ^ q / 4) ^ 2 := by
  obtain ⟨hL, hV⟩ := gateInput_sq_aux hq hw hM hmq z hz
    (fun ω => tlweAdd (tlweAdd (c1 ω) (c2 ω)) (tlweAdd (c1 ω) (c2 ω)))
    ((measurable_of_countable (fun p : Tlwe (ZMod (2 ^ q)) n × Tlwe (ZMod (2 ^ q)) n =>
      tlweAdd (tlweAdd p.1 p.2) (tlweAdd p.1 p.2))).comp (hc1m.prodMk hc2m))
    (2) (2) e1 e2 he1L he2L hv1 hv2 he12 ρ hρ hρρ hρe1 hρe2
  refine le_of_le_of_eq (measureReal_margin_le (q := q) hL hV 4 (by norm_num) _ ?_) ?_
  swap
  · push_cast; ring
  intro ω hω hmar
  exact hω <| tlwePhase_homXor_err hB hb hl hq hw P hP hM hm hmq s z hz (bk ω) (ksk ω) (E ω) (E' ω)
    (hkeys ω) (c1 ω) (c2 ω) x1 x2 (e1 ω) (e2 ω) (hc1 ω) (hc2 ω)
    (by simpa [sub_eq_add_neg] using hmar)

end Torqus
