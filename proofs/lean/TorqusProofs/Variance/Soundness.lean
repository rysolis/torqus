/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Variance.Policy
public import TorqusProofs.Leveled.PublicKey

/-!
# VarianceNoisePolicy bounds the errors

One result per operation: with the hypotheses below, the output's phase is
its message plus an error, and each coefficient of that error, as a fraction
of the Torus, has second moment at most what `VarianceNoisePolicy`
(`include/torqus/utility/analysis/variance_noise.hpp`) computes from the keys'
and the inputs' bounds. The other variance files are the steps of these.
-/

@[expose] public section

namespace Torqus

open MeasureTheory ProbabilityTheory Polynomial
open scoped ProbabilityTheory

variable {Ω : Type*} [MeasurableSpace Ω] {μ : Measure Ω}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: specification

The hypotheses and the errors the results are stated in. `μ[f]` is the
expectation of `f` under the probability measure `μ`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- An error in units of `2^-q`, as a fraction of the Torus: `x / 2^q`. -/
noncomputable def toTorus (q : ℕ) (x : ℤ) : ℝ := x / 2 ^ q

/-- A key's noise `E`, row `r` and coefficient `m`: measurable, each
coefficient square-integrable, of mean `0`, any two uncorrelated, and of
second moment at most `V` as a fraction of the Torus. -/
structure KeyNoise (μ : Measure Ω) (q : ℕ) {ι κ : Type*} [MeasurableSpace (ι → κ → ℤ)]
    (E : Ω → ι → κ → ℤ) (V : ℝ) : Prop where
  measurable : Measurable E
  memLp : ∀ r m, MemLp (fun ω => (E ω r m : ℝ)) 2 μ
  mean_zero : ∀ r m, μ[fun ω => (E ω r m : ℝ)] = 0
  uncorrelated : ∀ r m r' m', (r, m) ≠ (r', m') → μ[fun ω => (E ω r m : ℝ) * E ω r' m'] = 0
  second_moment_le : ∀ r m, μ[fun ω => toTorus q (E ω r m) ^ 2] ≤ V

/-- The error `X` is square-integrable and of second moment at most `v` as a
fraction of the Torus. -/
structure SecondMomentLe (μ : Measure Ω) (q : ℕ) (X : Ω → ℤ) (v : ℝ) : Prop where
  memLp : MemLp (fun ω => (X ω : ℝ)) 2 μ
  le : μ[fun ω => toTorus q (X ω) ^ 2] ≤ v

/-- The errors `X` and `Y` are uncorrelated: `E[X * Y] = 0`. -/
def Uncorrelated (μ : Measure Ω) (X Y : Ω → ℤ) : Prop :=
  μ[fun ω => (X ω : ℝ) * Y ω] = 0

/-- A public key's noise `E`, sample `i`: measurable, each sample's error
square-integrable, any two uncorrelated, and of second moment at most `V` as a
fraction of the Torus. -/
structure SampleNoise (μ : Measure Ω) (q : ℕ) {ι : Type*} [MeasurableSpace (ι → ℤ)]
    (E : Ω → ι → ℤ) (V : ℝ) : Prop where
  measurable : Measurable E
  memLp : ∀ i, MemLp (fun ω => (E ω i : ℝ)) 2 μ
  uncorrelated : ∀ i i', i ≠ i' → μ[fun ω => (E ω i : ℝ) * E ω i'] = 0
  second_moment_le : ∀ i, μ[fun ω => toTorus q (E ω i) ^ 2] ≤ V

/-- The choices `pick` of public-key encryption, one per sample: measurable,
each `0` or `1`, and of mean `1 / 2`, as `bit(eng_.get())` draws them. -/
structure UniformPick (μ : Measure Ω) {K : ℕ} (pick : Ω → Fin K → ℕ) : Prop where
  measurable : Measurable pick
  le_one : ∀ ω i, pick ω i ≤ 1
  mean_half : ∀ i, μ[fun ω => (pick ω i : ℝ)] = 1 / 2

/-- The Independence Heuristic (Chillotti et al., Assumption 3.11) between the
rounding errors `ρ` of a decomposition and an error `X`: the rounding errors
are pairwise uncorrelated and each uncorrelated with `X`. -/
structure IndependenceHeuristic (μ : Measure Ω) {ι : Type*} (ρ : Ω → ι → ℤ) (X : Ω → ℤ) :
    Prop where
  rounding : ∀ x x', x ≠ x' → Uncorrelated μ (fun ω => ρ ω x) (fun ω => ρ ω x')
  with_error : ∀ x, Uncorrelated μ (fun ω => ρ ω x) X

/-- `ExternalProduct`'s error (`trlwePhase_externalProduct_err`) on a TRLWE `c`
of error `e`, by a TRGSW of `μm` whose rows' noise is `E`:
`μm * e + extProdNoise + μm * extProdRound`. -/
def externalProductErr {N l : ℕ} (word q B b : ℕ) (s : Fin N → ℤ) (μm : ℕ)
    (c : Trlwe (ZMod (2 ^ q)) N) (E : Fin (2 * l) → Fin N → ℤ) (e : Fin N → ℤ) : Fin N → ℤ :=
  fun j => μm * e j + extProdNoise word q B l c E j + μm * extProdRound word q B b l s c j

/-- `CMux`'s error (`trlwePhase_cmux_err`) on `cand0` and `cand1` of errors `e0`
and `e1`, by a TRGSW of `μm` whose rows' noise is `E`: the error of the
candidate `μm` selects plus the external product's on `cand1 - cand0`. -/
def cmuxErr {N l : ℕ} (word q B b : ℕ) (s : Fin N → ℤ) (μm : ℕ)
    (cand0 cand1 : Trlwe (ZMod (2 ^ q)) N) (E : Fin (2 * l) → Fin N → ℤ) (e0 e1 : Fin N → ℤ) :
    Fin N → ℤ :=
  fun j => (if μm = 0 then e0 j else e1 j) + extProdNoise word q B l (trlweSub cand1 cand0) E j +
    μm * extProdRound word q B b l s (trlweSub cand1 cand0) j

/-- The rounding errors of the decomposition in BlindRotate's round `k`: of
`rotate(acc, a_k) - acc` (`blindRotateDiff`). -/
def blindRotateRound [NeZero N] {n l : ℕ} (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N)
    (word B b : ℕ) (tv : Trlwe (ZMod (2 ^ q)) N) (amount : Fin (n + 1) → ℕ)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (k : Fin n) : Fin N ⊕ Fin N → ℤ :=
  trlweDigitRound word q B b l (blindRotateDiff q P word B l tv amount bk k)

/-- `GateBootstrap`'s error inside a gate (`gateTail`, `mu = 1/4`): BlindRotate's
error on `gateTestVector` by `gateAmount`, at coefficient `0`
(`gateBootstrapErr`). -/
noncomputable def gateBootstrapErrInGate [NeZero N] {n l : ℕ} (q : ℕ)
    (P : PolyMul (ZMod (2 ^ q)) N) (word B b : ℕ) (s : Fin N → ℕ) (combined : Tlwe (ZMod (2 ^ q)) n)
    (z : Fin n → ℕ) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (E : Fin n → Fin (2 * l) → Fin N → ℤ) :
    ℤ :=
  gateBootstrapErr q P word B b l word q (fun j => (s j : ℤ))
    (((torusOf q 1 4).val / 2 : ℕ) : ZMod (2 ^ q)) combined z bk E

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

section Steps

private theorem integral_toTorus_sq (q : ℕ) (X : Ω → ℤ) :
    μ[fun ω => toTorus q (X ω) ^ 2] = (∫ ω, (X ω : ℝ) ^ 2 ∂μ) / ((2 : ℝ) ^ q) ^ 2 := by
  simp only [toTorus, div_pow]
  exact integral_div _ _

private theorem SecondMomentLe.integral_le {q : ℕ} {X : Ω → ℤ} {v : ℝ}
    (h : SecondMomentLe μ q X v) : ∫ ω, (X ω : ℝ) ^ 2 ∂μ ≤ v * ((2 : ℝ) ^ q) ^ 2 := by
  have h' := h.le
  rw [integral_toTorus_sq, div_le_iff₀ (by positivity)] at h'
  exact h'

private theorem secondMomentLe_of {q : ℕ} {X : Ω → ℤ} {bound v : ℝ}
    (hX : MemLp (fun ω => (X ω : ℝ)) 2 μ) (h : ∫ ω, (X ω : ℝ) ^ 2 ∂μ ≤ bound)
    (hv : bound / ((2 : ℝ) ^ q) ^ 2 = v) : SecondMomentLe μ q X v :=
  ⟨hX, by rw [integral_toTorus_sq, ← hv]; exact div_le_div_of_nonneg_right h (by positivity)⟩

private theorem KeyNoise.integral_sq_le {q : ℕ} {ι κ : Type*} [MeasurableSpace (ι → κ → ℤ)]
    {E : Ω → ι → κ → ℤ} {V : ℝ} (h : KeyNoise μ q E V) (r : ι) (m : κ) :
    ∫ ω, (E ω r m : ℝ) ^ 2 ∂μ ≤ V * ((2 : ℝ) ^ q) ^ 2 :=
  SecondMomentLe.integral_le ⟨h.memLp r m, h.second_moment_le r m⟩

private theorem mul_div_two_pow (q : ℕ) (V : ℝ) :
    V * ((2 : ℝ) ^ q) ^ 2 / ((2 : ℝ) ^ q) ^ 2 = V := by
  field_simp

private theorem toPhase_add {q N : ℕ} (e1 e2 : Fin N → ℤ) :
    toPhase q (e1 + e2) = toPhase q e1 + toPhase q e2 := by
  simp only [toPhase, ← map_add, ← toPoly_add]
  congr 1
  congr 1
  funext j
  simp

private theorem toPhase_sub {q N : ℕ} (e1 e2 : Fin N → ℤ) :
    toPhase q (e1 - e2) = toPhase q e1 - toPhase q e2 := by
  simp only [toPhase, ← map_sub, ← toPoly_sub]
  congr 1
  congr 1
  funext j
  simp

private theorem mk_C_natCast {q N : ℕ} (μm : ℕ) :
    Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N) (C (μm : ZMod (2 ^ q))) =
      (μm : PhaseRing q N) := by
  rw [map_natCast C, map_natCast]

private theorem toPhase_natCast_mul {q N : ℕ} (μm : ℕ) (e : Fin N → ℤ) :
    toPhase q (fun j => (μm : ℤ) * e j) = (μm : PhaseRing q N) * toPhase q e := by
  rw [← mk_C_natCast, toPhase, toPhase, ← map_mul]
  congr 1
  simp only [toPoly, Finset.mul_sum, ← mul_assoc, ← C_mul]
  push_cast
  rfl

end Steps

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

section Results

variable [IsProbabilityMeasure μ]

omit [IsProbabilityMeasure μ] in
/-- `Add` (`leveled::Add`): for TRLWEs `c` and `d` of messages `m1`, `m2` and
errors `e1`, `e2`, each coefficient of second moment at most `v1`, `v2` and
uncorrelated, the sum is of message `m1 + m2` and error `e1 + e2`, each
coefficient of second moment at most `VarianceNoisePolicy<Add>`'s value. -/
theorem add_variance {q N : ℕ} (s : Fin N → ℤ) (c d : Ω → Trlwe (ZMod (2 ^ q)) N)
    (m1 m2 : Ω → PhaseRing q N) (e1 e2 : Ω → Fin N → ℤ)
    (hc : ∀ ω, HasError s (c ω) (m1 ω) (e1 ω)) (hd : ∀ ω, HasError s (d ω) (m2 ω) (e2 ω))
    {v1 v2 : ℝ} (h1 : ∀ j, SecondMomentLe μ q (fun ω => e1 ω j) v1)
    (h2 : ∀ j, SecondMomentLe μ q (fun ω => e2 ω j) v2)
    (h12 : ∀ j, Uncorrelated μ (fun ω => e1 ω j) (fun ω => e2 ω j)) :
    (∀ ω, HasError s (trlweAdd (c ω) (d ω)) (m1 ω + m2 ω) (e1 ω + e2 ω)) ∧
      ∀ j, SecondMomentLe μ q (fun ω => (e1 ω + e2 ω) j) (addVariance v1 v2) := by
  refine ⟨fun ω => ?_, fun j => ?_⟩
  · simp only [HasError] at *
    rw [trlwePhase_add, hc ω, hd ω, toPhase_add]
    ring
  · have h := integral_trlweAddErr_sq_le (μ := μ) e1 e2 (fun j => (h1 j).memLp)
      (fun j => (h2 j).memLp) (fun j => (h1 j).integral_le) (fun j => (h2 j).integral_le) h12 j
    refine secondMomentLe_of ?_ h ?_
    · have e : (fun ω => (((e1 ω + e2 ω) j : ℤ) : ℝ)) =
          (fun ω => (e1 ω j : ℝ)) + fun ω => (e2 ω j : ℝ) := by
        funext ω; simp
      rw [e]
      exact (h1 j).memLp.add (h2 j).memLp
    · rw [addVariance]
      field_simp

omit [IsProbabilityMeasure μ] in
/-- `Sub` (`leveled::Sub`), as `add_variance`: the difference is of message
`m1 - m2` and error `e1 - e2`, each coefficient of second moment at most
`VarianceNoisePolicy<Sub>`'s value. -/
theorem sub_variance {q N : ℕ} (s : Fin N → ℤ) (c d : Ω → Trlwe (ZMod (2 ^ q)) N)
    (m1 m2 : Ω → PhaseRing q N) (e1 e2 : Ω → Fin N → ℤ)
    (hc : ∀ ω, HasError s (c ω) (m1 ω) (e1 ω)) (hd : ∀ ω, HasError s (d ω) (m2 ω) (e2 ω))
    {v1 v2 : ℝ} (h1 : ∀ j, SecondMomentLe μ q (fun ω => e1 ω j) v1)
    (h2 : ∀ j, SecondMomentLe μ q (fun ω => e2 ω j) v2)
    (h12 : ∀ j, Uncorrelated μ (fun ω => e1 ω j) (fun ω => e2 ω j)) :
    (∀ ω, HasError s (trlweSub (c ω) (d ω)) (m1 ω - m2 ω) (e1 ω - e2 ω)) ∧
      ∀ j, SecondMomentLe μ q (fun ω => (e1 ω - e2 ω) j) (addVariance v1 v2) := by
  refine ⟨fun ω => ?_, fun j => ?_⟩
  · simp only [HasError] at *
    rw [trlwePhase_sub, hc ω, hd ω, toPhase_sub]
    ring
  · have h := integral_trlweSubErr_sq_le (μ := μ) e1 e2 (fun j => (h1 j).memLp)
      (fun j => (h2 j).memLp) (fun j => (h1 j).integral_le) (fun j => (h2 j).integral_le) h12 j
    refine secondMomentLe_of ?_ h ?_
    · have e : (fun ω => (((e1 ω - e2 ω) j : ℤ) : ℝ)) =
          (fun ω => (e1 ω j : ℝ)) - fun ω => (e2 ω j : ℝ) := by
        funext ω; simp
      rw [e]
      exact (h1 j).memLp.sub (h2 j).memLp
    · rw [addVariance]
      field_simp

omit [IsProbabilityMeasure μ] in
/-- Public-key encryption (`Encryptor<PublicKey>`, `tlwePublicEncrypt`): for
samples `pk` whose phases under `s` are their errors `E`, a noise of bound `V`,
and choices `pick` independent of `E`, the ciphertext of `m` has phase `m` plus
the error `∑ i, pick i * E i`, of second moment at most
`public_key_encryption_variance`'s value. -/
theorem publicEncrypt_variance {q n K : ℕ} (s : Fin n → ZMod (2 ^ q))
    (pk : Ω → Fin K → Tlwe (ZMod (2 ^ q)) n) (E : Ω → Fin K → ℤ)
    (hpk : ∀ ω i, tlwePhase s (pk ω i) = (E ω i : ZMod (2 ^ q))) {V : ℝ}
    (hE : SampleNoise μ q E V) (pick : Ω → Fin K → ℕ) (hpick : UniformPick μ pick)
    (hind : pick ⟂ᵢ[μ] E) (m : ZMod (2 ^ q)) :
    (∀ ω, tlwePhase s (tlwePublicEncrypt (pk ω) (pick ω) m) =
        m + ((∑ i, (pick ω i : ℤ) * E ω i : ℤ) : ZMod (2 ^ q))) ∧
      SecondMomentLe μ q (fun ω => ∑ i, (pick ω i : ℤ) * E ω i)
        (publicKeyEncryptionVariance K V) := by
  refine ⟨fun ω => ?_, ?_⟩
  · rw [tlwePhase_tlwePublicEncrypt]
    push_cast
    simp only [hpk]
  · have hmul : ∀ (f : (Fin K → ℕ) → ℝ) (g : (Fin K → ℤ) → ℝ),
        ∫ ω, f (pick ω) * g (E ω) ∂μ = (∫ ω, f (pick ω) ∂μ) * ∫ ω, g (E ω) ∂μ :=
      integral_comp_mul_comp_of_indepFun hpick.measurable hE.measurable hind
    have hpm : ∀ i, MemLp (fun ω => (pick ω i : ℝ)) ⊤ μ := fun i =>
      memLp_top_of_bound
        ((measurable_of_countable (fun p : Fin K → ℕ => (p i : ℝ))).comp
          hpick.measurable).aestronglyMeasurable 1
        (Filter.Eventually.of_forall fun ω => by
          have := hpick.le_one ω i
          simp only [Real.norm_eq_abs, Nat.abs_cast]
          exact_mod_cast this)
    let X : Fin K → Ω → ℝ := fun i ω => (pick ω i : ℝ) * (E ω i : ℝ)
    have hX : ∀ i, MemLp (X i) 2 μ := fun i => (hpm i).mul (hE.memLp i)
    have hcast : (fun ω => (((∑ i, (pick ω i : ℤ) * E ω i : ℤ)) : ℝ)) =
        fun ω => ∑ i, X i ω := by
      funext ω
      simp [X]
    have hsq : ∀ p : ℕ, p ≤ 1 → (p : ℝ) ^ 2 = p := by
      intro p hp
      rcases (show p = 0 ∨ p = 1 by omega) with h | h <;> simp [h]
    refine secondMomentLe_of (bound := K / 2 * (V * ((2 : ℝ) ^ q) ^ 2)) ?_ ?_ ?_
    · rw [hcast]
      exact memLp_finsetSum _ fun i _ => hX i
    · have hint : (fun ω => (((∑ i, (pick ω i : ℤ) * E ω i : ℤ)) : ℝ) ^ 2) =
          fun ω => (∑ i, X i ω) ^ 2 := by
        funext ω
        simp [X]
      rw [hint, integral_sq_sum_of_uncorrelated _ X hX]
      · calc ∑ i, ∫ ω, X i ω ^ 2 ∂μ
            ≤ ∑ _i : Fin K, 1 / 2 * (V * ((2 : ℝ) ^ q) ^ 2) := by
              refine Finset.sum_le_sum fun i _ => ?_
              have e := hmul (fun p => (p i : ℝ) ^ 2) (fun e => (e i : ℝ) ^ 2)
              have hp2 : ∫ ω, (pick ω i : ℝ) ^ 2 ∂μ = 1 / 2 := by
                rw [← hpick.mean_half i]
                exact integral_congr_ae (Filter.Eventually.of_forall fun ω =>
                  hsq _ (hpick.le_one ω i))
              have hE2 : ∫ ω, (E ω i : ℝ) ^ 2 ∂μ ≤ V * ((2 : ℝ) ^ q) ^ 2 :=
                SecondMomentLe.integral_le ⟨hE.memLp i, hE.second_moment_le i⟩
              rw [show (fun ω => X i ω ^ 2) =
                fun ω => (pick ω i : ℝ) ^ 2 * (E ω i : ℝ) ^ 2 by funext ω; simp only [X]; ring,
                e, hp2]
              linarith
          _ = K / 2 * (V * ((2 : ℝ) ^ q) ^ 2) := by
              simp only [Finset.sum_const, Finset.card_univ, Fintype.card_fin, nsmul_eq_mul]
              ring
      · intro i _ j _ hij
        have e := hmul (fun p => (p i : ℝ) * p j) (fun e => (e i : ℝ) * e j)
        rw [show (fun ω => X i ω * X j ω) =
          fun ω => (pick ω i : ℝ) * pick ω j * ((E ω i : ℝ) * E ω j) by
            funext ω; simp only [X]; ring, e]
        have h0 := hE.uncorrelated i j hij
        simp only at h0
        rw [h0, mul_zero]
    · rw [publicKeyEncryptionVariance]
      field_simp

/-- `ExternalProduct` (`external_product.hpp`): for a TRGSW `bk` of `μm ≤ 1`
whose rows' noise `E` is a key's noise of bound `V`, and a TRLWE `c` of message
`m` and error `e`, each coefficient of second moment at most `v`, with `c` and
`e` independent of `E` and the Independence Heuristic between `c`'s rounding
errors and each coefficient of `e`, the product is of message `μm * m` and
error `externalProductErr`, each coefficient of second moment at most
`VarianceNoisePolicy<ExternalProduct>`'s value. -/
theorem externalProduct_variance {word q B b l N μm : ℕ} (hG : GadgetParams word q B b l)
    (hμ : μm ≤ 1) (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1)
    (bk : Ω → Trgsw (ZMod (2 ^ q)) N l) (E : Ω → Fin (2 * l) → Fin N → ℤ)
    (hbk : ∀ ω, IsTrgsw b s μm (E ω) (bk ω)) {V : ℝ} (hE : KeyNoise μ q E V)
    (c : Ω → Trlwe (ZMod (2 ^ q)) N) (m : Ω → PhaseRing q N) (e : Ω → Fin N → ℤ)
    (hc : ∀ ω, HasError s (c ω) (m ω) (e ω)) {v : ℝ}
    (he : ∀ j, SecondMomentLe μ q (fun ω => e ω j) v)
    (hm : Measurable fun ω => (c ω, e ω)) (hind : (fun ω => (c ω, e ω)) ⟂ᵢ[μ] E)
    (hH : ∀ j, IndependenceHeuristic μ (fun ω => trlweDigitRound word q B b l (c ω))
      (fun ω => e ω j)) :
    (∀ ω, HasError s (externalProduct q P word B l (bk ω) (c ω)) (μm * m ω)
        (externalProductErr word q B b s μm (c ω) (E ω) (e ω))) ∧
      ∀ j, SecondMomentLe μ q (fun ω => externalProductErr word q B b s μm (c ω) (E ω) (e ω) j)
        (externalProductVariance N B l V v) := by
  obtain ⟨hB, hb, hl, -⟩ := id hG
  refine ⟨fun ω => ?_, fun j => ?_⟩
  · have h := trlwePhase_externalProduct_err hG P hP s (bk ω) (c ω) (E ω)
      (hbk ω)
    have hsplit : externalProductErr word q B b s μm (c ω) (E ω) (e ω) =
        (fun j => (μm : ℤ) * e ω j) + fun j => extProdNoise word q B l (c ω) (E ω) j +
          μm * extProdRound word q B b l s (c ω) j := by
      funext j
      simp only [externalProductErr, Pi.add_apply]
      ring
    simp only [HasError] at hc ⊢
    rw [h, hc ω, hsplit, toPhase_add, toPhase_natCast_mul, mk_C_natCast]
    simp only [toPhase]
    ring
  · let y : Trlwe (ZMod (2 ^ q)) N × (Fin N → ℤ) → ℝ := fun p => (μm : ℝ) * (p.2 j : ℝ)
    have hyL : MemLp (fun ω => y (c ω, e ω)) 2 μ := (he j).memLp.const_mul _
    have hρy : ∀ x, ∫ ω, (trlweDigitRound word q B b l (c ω) x : ℝ) * y (c ω, e ω) ∂μ = 0 := by
      intro x
      have h0 : ∫ ω, (trlweDigitRound word q B b l (c ω) x : ℝ) * e ω j ∂μ = 0 :=
        (hH j).with_error x
      rw [show (fun ω => (trlweDigitRound word q B b l (c ω) x : ℝ) * y (c ω, e ω)) =
        fun ω => (μm : ℝ) * ((trlweDigitRound word q B b l (c ω) x : ℝ) * e ω j) from
          funext fun ω => by simp only [y]; ring, integral_const_mul, h0, mul_zero]
    have hL := (extProdErr_memLp_and_sq_le hG hμ s hs hm hE.measurable hind hE.mean_zero
      hE.uncorrelated hE.integral_sq_le hE.memLp (fun p => p.1) y hyL (hH j).rounding hρy j).1
    have hint := integral_externalProductErr_sq_le hG hμ s hs c e hm hE.measurable hind
      hE.mean_zero hE.uncorrelated hE.integral_sq_le hE.memLp (fun j => (he j).memLp)
      (fun j => (he j).integral_le) (hH j).rounding (fun x j => (hH j).with_error x) j
    refine secondMomentLe_of ?_ hint ?_
    · rw [show (fun ω => ((externalProductErr word q B b s μm (c ω) (E ω) (e ω) j : ℤ) : ℝ)) =
        fun ω => y (c ω, e ω) + (extProdNoise word q B l (c ω) (E ω) j : ℝ) +
          μm * (extProdRound word q B b l s (c ω) j : ℝ) from
            funext fun ω => by simp only [externalProductErr, y]; push_cast; ring]
      exact hL
    · have h := externalProductVariance_eq hB hb hl (V * ((2 : ℝ) ^ q) ^ 2)
        (v * ((2 : ℝ) ^ q) ^ 2) (N := N)
      rw [mul_div_two_pow, mul_div_two_pow] at h
      exact h.symm

/-- `CMux` (`cmux.hpp`): for a TRGSW `bk` of `μm ≤ 1` whose rows' noise `E` is
a key's noise of bound `V`, and TRLWEs `cand0`, `cand1` of messages `m0`, `m1`
and errors `e0`, `e1`, each coefficient of second moment at most `v0`, `v1`,
with the candidates and their errors independent of `E` and the Independence
Heuristic between the rounding errors of `cand1 - cand0` and each coefficient
of the selected error, the output is of the message `μm` selects and error
`cmuxErr`, each coefficient of second moment at most
`VarianceNoisePolicy<CMux>`'s value. -/
theorem cmux_variance {word q B b l N μm : ℕ} (hG : GadgetParams word q B b l) (hμ : μm ≤ 1)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1)
    (bk : Ω → Trgsw (ZMod (2 ^ q)) N l) (E : Ω → Fin (2 * l) → Fin N → ℤ)
    (hbk : ∀ ω, IsTrgsw b s μm (E ω) (bk ω)) {V : ℝ} (hE : KeyNoise μ q E V)
    (cand0 cand1 : Ω → Trlwe (ZMod (2 ^ q)) N) (m0 m1 : Ω → PhaseRing q N)
    (e0 e1 : Ω → Fin N → ℤ) (hc0 : ∀ ω, HasError s (cand0 ω) (m0 ω) (e0 ω))
    (hc1 : ∀ ω, HasError s (cand1 ω) (m1 ω) (e1 ω)) {v0 v1 : ℝ}
    (he0 : ∀ j, SecondMomentLe μ q (fun ω => e0 ω j) v0)
    (he1 : ∀ j, SecondMomentLe μ q (fun ω => e1 ω j) v1)
    (hm : Measurable fun ω => (cand0 ω, cand1 ω, e0 ω, e1 ω))
    (hind : (fun ω => (cand0 ω, cand1 ω, e0 ω, e1 ω)) ⟂ᵢ[μ] E)
    (hH : ∀ j, IndependenceHeuristic μ
      (fun ω => trlweDigitRound word q B b l (trlweSub (cand1 ω) (cand0 ω)))
      (fun ω => (if μm = 0 then e0 ω else e1 ω) j)) :
    (∀ ω, HasError s (cmux q P word B l (bk ω) (cand0 ω) (cand1 ω))
        (if μm = 0 then m0 ω else m1 ω)
        (cmuxErr word q B b s μm (cand0 ω) (cand1 ω) (E ω) (e0 ω) (e1 ω))) ∧
      ∀ j, SecondMomentLe μ q
        (fun ω => cmuxErr word q B b s μm (cand0 ω) (cand1 ω) (E ω) (e0 ω) (e1 ω) j)
        (cmuxVariance N B l V v0 v1) := by
  obtain ⟨hB, hb, hl, -⟩ := id hG
  refine ⟨fun ω => ?_, fun j => ?_⟩
  · have h := trlwePhase_cmux_err hG hμ P hP s (bk ω) (cand0 ω) (cand1 ω) (E ω)
      (hbk ω)
    have hsplit : cmuxErr word q B b s μm (cand0 ω) (cand1 ω) (E ω) (e0 ω) (e1 ω) =
        (if μm = 0 then e0 ω else e1 ω) +
          fun j => extProdNoise word q B l (trlweSub (cand1 ω) (cand0 ω)) (E ω) j +
            μm * extProdRound word q B b l s (trlweSub (cand1 ω) (cand0 ω)) j := by
      funext j
      simp only [cmuxErr, Pi.add_apply]
      split_ifs <;> ring
    simp only [HasError] at hc0 hc1 ⊢
    rw [h, hsplit, toPhase_add]
    split_ifs
    · rw [hc0 ω]; simp only [toPhase]; ring
    · rw [hc1 ω]; simp only [toPhase]; ring
  · have hsel : ∀ x j, ∫ ω, (trlweDigitRound word q B b l (trlweSub (cand1 ω) (cand0 ω)) x : ℝ) *
        ((if μm = 0 then e0 ω j else e1 ω j : ℤ) : ℝ) ∂μ = 0 := by
      intro x j
      have h0 := (hH j).with_error x
      simp only [Uncorrelated] at h0
      split_ifs at h0 ⊢ <;> exact h0
    obtain ⟨hL, hint⟩ := cmuxErr_memLp_and_sq_le hG hμ s hs cand0 cand1 e0 e1 hm
      hE.measurable hind hE.mean_zero hE.uncorrelated hE.integral_sq_le hE.memLp
      (fun j => (he0 j).memLp) (fun j => (he1 j).memLp) (fun j => (he0 j).integral_le)
      (fun j => (he1 j).integral_le) (hH j).rounding hsel j
    refine secondMomentLe_of hL hint ?_
    have h := cmuxVariance_eq hB hb hl (V * ((2 : ℝ) ^ q) ^ 2) (v0 * ((2 : ℝ) ^ q) ^ 2)
      (v1 * ((2 : ℝ) ^ q) ^ 2) (N := N)
    rw [mul_div_two_pow, mul_div_two_pow, mul_div_two_pow] at h
    exact h.symm

/-- `BlindRotate` (`blindrotate.hpp`): for bootstrap keys `bk i`, TRGSWs of
`z i ≤ 1` whose rows' noise `E i` is a key's noise of bound `V`, with round
`k`'s noise independent of the rounds before it and the Independence
Heuristic between round `k`'s rounding errors and each coefficient of the
error after the rounds before it, the output is of message
`X^((2N - b) % 2N + ∑ i, a_i * z i)` times `tv`'s phase and error
`blindRotateErr`, each coefficient of second moment at most
`VarianceNoisePolicy<BlindRotate>::from_key_variance`. -/
theorem blindRotate_variance [NeZero N] {n word q B b l : ℕ} (hG : GadgetParams word q B b l)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1) (tv : Trlwe (ZMod (2 ^ q)) N)
    (amount : Fin (n + 1) → ℕ) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Ω → Fin n → Trgsw (ZMod (2 ^ q)) N l) (E : Ω → Fin n → Fin (2 * l) → Fin N → ℤ)
    (hbk : ∀ ω i, IsTrgsw b s (z i) (E ω i) (bk ω i)) (hbkm : Measurable bk) {V : ℝ}
    (hE : ∀ i, KeyNoise μ q (fun ω => E ω i) V)
    (hind : ∀ k, (fun ω => roundsBefore (bk ω) (E ω) k) ⟂ᵢ[μ] fun ω => E ω k)
    (hH : ∀ k j, IndependenceHeuristic μ
      (fun ω => blindRotateRound q P word B b tv amount (bk ω) k)
      (fun ω => blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k j)) :
    (∀ ω, HasError s (blindRotate q P word B l tv amount (bk ω))
        (Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
            (X ^ ((2 * N - amount (Fin.last n)) % (2 * N) +
              ∑ i : Fin n, amount i.castSucc * z i)) *
          trlwePhase (fun j => (s j : ZMod (2 ^ q))) tv)
        (blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) n)) ∧
      ∀ j, SecondMomentLe μ q
        (fun ω => blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) n j)
        (blindRotateVariance n N B l V) := by
  obtain ⟨hB, hb, hl, -⟩ := id hG
  refine ⟨fun ω => ?_, fun j => ?_⟩
  · exact trlwePhase_blindRotate_err hG P hP s tv amount z hz (bk ω) (E ω)
      (hbk ω)
  · have hEm : Measurable E := Measurable.of_eval fun i => (hE i).measurable
    obtain ⟨hL, hint⟩ := blindRotateErr_memLp_and_sq_le hG P s hs tv amount z hz bk E hbkm
      hEm hind (fun k => (hE k).mean_zero) (fun k => (hE k).uncorrelated)
      (fun k => (hE k).integral_sq_le) (fun k => (hE k).memLp) (fun k => (hH k j).rounding)
      (fun k x j => (hH k j).with_error x) n le_rfl j
    refine secondMomentLe_of hL hint ?_
    have h := blindRotateVariance_eq hB hb hl (V * ((2 : ℝ) ^ q) ^ 2) (n := n) (N := N)
    rw [mul_div_two_pow] at h
    exact h.symm

/-- A gate's output error `gateTailErr`, the error of `HomAnd`, `HomOr`,
`HomAndNot` and `HomXor` when the inputs are within the margin
(`tlwePhase_homAnd_err` and the others): for bootstrap keys as in
`blindRotate_variance`, BlindRotate on `gateTestVector` by `gateAmount`, and a
key-switching key's noise `E'` a key's noise of bound `V'`, independent of the
bootstrap keys, with the Independence Heuristic between the key switch's
rounding errors and `GateBootstrap`'s error, it has second moment at most
`gate_output_variance`, the key switch within one Torus. -/
theorem gateOutput_variance [NeZero N] {n word q B b l K kb t : ℕ}
    (hG : GadgetParams word q B b l) (hGK : GadgetParams word q K kb t)
    (P : PolyMul (ZMod (2 ^ q)) N) (s : Fin N → ℕ) (hs : ∀ j, s j ≤ 1)
    (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1) (combined : Tlwe (ZMod (2 ^ q)) n)
    (bk : Ω → Fin n → Trgsw (ZMod (2 ^ q)) N l) (E : Ω → Fin n → Fin (2 * l) → Fin N → ℤ)
    (hbkm : Measurable bk) {V : ℝ} (hE : ∀ i, KeyNoise μ q (fun ω => E ω i) V)
    (hind : ∀ k, (fun ω => roundsBefore (bk ω) (E ω) k) ⟂ᵢ[μ] fun ω => E ω k)
    (E' : Ω → Fin N → Fin t → ℤ) {V' : ℝ} (hE' : KeyNoise μ q E' V')
    (hind' : (fun ω => (bk ω, E ω)) ⟂ᵢ[μ] E')
    (hH : ∀ k j, IndependenceHeuristic μ
      (fun ω => blindRotateRound q P word B b (gateTestVector q)
        (gateAmount (N := N) word q combined) (bk ω) k)
      (fun ω => blindRotateErr q P word B b l (fun j => (s j : ℤ)) (gateTestVector q)
        (gateAmount (N := N) word q combined) z (bk ω) (E ω) k j))
    (hH' : IndependenceHeuristic μ
      (fun ω => gateKeySwitchRound q P word B l K kb t combined (bk ω))
      (fun ω => gateBootstrapErrInGate q P word B b s combined z (bk ω) (E ω))) :
    SecondMomentLe μ q (fun ω => gateTailErr q P word B b l K kb t s z combined (bk ω) (E ω) (E' ω))
      (gateOutputVariance n N B l K t q q V V') := by
  obtain ⟨hB, hb, hl, -⟩ := id hG
  obtain ⟨hK, hkb, ht, -⟩ := hGK
  have hEm : Measurable E := Measurable.of_eval fun i => (hE i).measurable
  have j0 : Fin N := ⟨0, NeZero.pos N⟩
  obtain ⟨hL, hint⟩ := gateTailErr_memLp_and_sq_le hG P hK hkb ht s hs z hz combined bk E
    E' hbkm hEm hE'.measurable hind (fun k => (hE k).mean_zero) (fun k => (hE k).uncorrelated)
    (fun k => (hE k).integral_sq_le) (fun k => (hE k).memLp) hind' hE'.mean_zero
    hE'.uncorrelated hE'.integral_sq_le hE'.memLp (fun k => (hH k j0).rounding)
    (fun k x j => (hH k j).with_error x) hH'.rounding hH'.with_error
  refine secondMomentLe_of hL hint ?_
  have h := gateOutputVariance_eq hB hb hl hK hkb ht (V * ((2 : ℝ) ^ q) ^ 2)
    (V' * ((2 : ℝ) ^ q) ^ 2) (n := n) (N := N)
  rw [mul_div_two_pow, mul_div_two_pow] at h
  exact h.symm

/-- The error `GateBootstrap` rotates by in a gate (`gate_bootstrap_input_variance`):
for the gate's sum `c` of its inputs, whose phase error is `a1 * e1 + a2 * e2`
with the coefficients' squares `GateNoiseShape`'s, `e1` and `e2` of second
moment at most `v1`, `v2` and uncorrelated, and the Independence Heuristic
between `c`'s rounding errors to multiples of `1 / (2N)` and each of `e1` and
`e2`, `a1 * e1 + a2 * e2` plus the rounding, `2N = 2^m` narrower than the
Torus, has second moment at most `gate_bootstrap_input_variance`. -/
theorem gateInput_variance {n N word q m : ℕ} (hq : q ≤ word) (hw : word ≤ 64)
    (hM : 2 * N = 2 ^ m) (hmq : m < q) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (c : Ω → Tlwe (ZMod (2 ^ q)) n) (hcm : Measurable c)
    (g : GateKind) (a1 a2 : ℤ) (h1 : (a1 : ℝ) ^ 2 = g.lhsCoefficientSquare)
    (h2 : (a2 : ℝ) ^ 2 = g.rhsCoefficientSquare) (e1 e2 : Ω → ℤ) {v1 v2 : ℝ}
    (hv1 : SecondMomentLe μ q e1 v1) (hv2 : SecondMomentLe μ q e2 v2)
    (h12 : Uncorrelated μ e1 e2)
    (hH1 : IndependenceHeuristic μ (fun ω => gateInputRound word q N m (c ω)) e1)
    (hH2 : IndependenceHeuristic μ (fun ω => gateInputRound word q N m (c ω)) e2) :
    SecondMomentLe μ q
      (fun ω => a1 * e1 ω + a2 * e2 ω + gateBootstrapRound (N := N) word q m (c ω) z)
      (gateBootstrapInputVariance g n N q v1 v2) := by
  obtain ⟨hL, hint⟩ := gateInput_memLp_and_sq_le hq hw hM hmq z hz c hcm a1 a2 e1 e2 hv1.memLp
    hv2.memLp hv1.integral_le hv2.integral_le h12 (fun ω => gateInputRound word q N m (c ω))
    (fun _ => rfl) hH1.rounding hH1.with_error hH2.with_error
  refine secondMomentLe_of hL hint ?_
  have h := gateBootstrapInputVariance_eq hM hmq g a1 a2 h1 h2 (v1 * ((2 : ℝ) ^ q) ^ 2)
    (v2 * ((2 : ℝ) ^ q) ^ 2) (n := n)
  rw [mul_div_two_pow, mul_div_two_pow] at h
  exact h.symm

end Results

end Torqus
