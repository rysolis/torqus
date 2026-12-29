/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Leveled.Phase
public import Mathlib.Probability.Independence.Integration
public import Mathlib.MeasureTheory.Function.L2Space

/-!
# Second moments of sums of random errors

The keys' noise is random (Mathlib's `ProbabilityTheory`), and so are the
ciphertexts and errors computed from it. TRLWEs and TLWEs take the discrete
σ-algebra, so any function of them is measurable. The lemmas here are the
facts about second moments the variance bounds use: uncorrelated errors add
their second moments, independent random variables multiply in expectation,
and a bounded error is square integrable with second moment at most its bound
squared.
-/

@[expose] public section

namespace Torqus

open MeasureTheory ProbabilityTheory

variable {Ω : Type*} [MeasurableSpace Ω] {μ : Measure Ω}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: specification

The objects the results are stated in. Check each against its docstring.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

section Instances

variable {R : Type*} {n N : ℕ}

/-- The discrete σ-algebra on the type `Trlwe R N`: every subset is measurable. -/
instance : MeasurableSpace (Trlwe R N) := ⊤

instance : MeasurableSingletonClass (Trlwe R N) := ⟨fun _ => MeasurableSpace.measurableSet_top⟩

instance [Countable R] : Countable (Trlwe R N) :=
  Function.Injective.countable (f := fun c : Trlwe R N => (c.a, c.b))
    (by rintro ⟨a, b⟩ ⟨a', b'⟩ h; simp only [Prod.mk.injEq] at h; rw [h.1, h.2])

/-- The discrete σ-algebra on the type `Tlwe R n`: every subset is measurable. -/
instance : MeasurableSpace (Tlwe R n) := ⊤

instance : MeasurableSingletonClass (Tlwe R n) := ⟨fun _ => MeasurableSpace.measurableSet_top⟩

instance [Countable R] : Countable (Tlwe R n) :=
  Function.Injective.countable (f := fun c : Tlwe R n => (c.a, c.b))
    (by rintro ⟨a, b⟩ ⟨a', b'⟩ h; simp only [Prod.mk.injEq] at h; rw [h.1, h.2])

end Instances

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

theorem integral_sq_add_of_integral_mul_eq_zero {X Y : Ω → ℝ} (hX : MemLp X 2 μ)
    (hY : MemLp Y 2 μ) (h : ∫ ω, X ω * Y ω ∂μ = 0) :
    ∫ ω, (X ω + Y ω) ^ 2 ∂μ = ∫ ω, X ω ^ 2 ∂μ + ∫ ω, Y ω ^ 2 ∂μ := by
  have hXY : Integrable (fun ω => X ω * Y ω) μ := hX.integrable_mul hY
  have e : (fun ω => (X ω + Y ω) ^ 2) =
      fun ω => (X ω ^ 2 + 2 * (X ω * Y ω)) + Y ω ^ 2 := by
    funext ω; ring
  rw [e, integral_add (f := fun ω => X ω ^ 2 + 2 * (X ω * Y ω)) (g := fun ω => Y ω ^ 2)
      (hX.integrable_sq.add (hXY.const_mul 2)) hY.integrable_sq,
    integral_add (f := fun ω => X ω ^ 2) (g := fun ω => 2 * (X ω * Y ω))
      hX.integrable_sq (hXY.const_mul 2), integral_const_mul, h]
  ring

theorem integral_sq_sum_of_uncorrelated {ι : Type*} (s : Finset ι) (X : ι → Ω → ℝ)
    (hX : ∀ i, MemLp (X i) 2 μ)
    (h : ∀ i ∈ s, ∀ j ∈ s, i ≠ j → ∫ ω, X i ω * X j ω ∂μ = 0) :
    ∫ ω, (∑ i ∈ s, X i ω) ^ 2 ∂μ = ∑ i ∈ s, ∫ ω, X i ω ^ 2 ∂μ := by
  classical
  induction s using Finset.induction_on with
  | empty => simp
  | insert a s ha ih =>
    have hs : MemLp (fun ω => ∑ i ∈ s, X i ω) 2 μ := memLp_finsetSum s (fun i _ => hX i)
    simp only [Finset.sum_insert ha]
    rw [integral_sq_add_of_integral_mul_eq_zero (hX a) hs, ih]
    · intro i hi j hj hij
      exact h i (Finset.mem_insert_of_mem hi) j (Finset.mem_insert_of_mem hj) hij
    · simp only [Finset.mul_sum]
      rw [integral_finsetSum (f := fun i ω => X a ω * X i ω) _ (fun i _ =>
        ((hX a).integrable_mul (hX i) : Integrable (fun ω => X a ω * X i ω) μ))]
      refine Finset.sum_eq_zero fun i hi => ?_
      exact h a (Finset.mem_insert_self a s) i (Finset.mem_insert_of_mem hi)
        (fun hai => ha (hai ▸ hi))

/-- `E[f(P) * g(E)] = E[f(P)] * E[g(E)]` for independent `P` and `E` with
countable values. -/
theorem integral_comp_mul_comp_of_indepFun {α β : Type*} [MeasurableSpace α] [Countable α]
    [MeasurableSingletonClass α] [MeasurableSpace β] [Countable β] [MeasurableSingletonClass β]
    {P : Ω → α} {E : Ω → β} (hP : Measurable P) (hE : Measurable E) (hind : P ⟂ᵢ[μ] E)
    (f : α → ℝ) (g : β → ℝ) :
    ∫ ω, f (P ω) * g (E ω) ∂μ = (∫ ω, f (P ω) ∂μ) * ∫ ω, g (E ω) ∂μ :=
  (hind.comp (measurable_of_countable f)
      (measurable_of_countable g)).integral_fun_mul_eq_mul_integral
    ((measurable_of_countable f).comp hP).aestronglyMeasurable
    ((measurable_of_countable g).comp hE).aestronglyMeasurable

/-- Adding `∑ a, c(P) a * E (π a)` to `y(P)`, with `E`'s entries independent of
`P`, mean `0`, pairwise uncorrelated, of second moment at most `V`, and
`|c| ≤ D`, adds at most `card κ * D^2 * V` to the second moment. -/
theorem integral_sq_add_noise_le [IsProbabilityMeasure μ] {α τ κ : Type*}
    [MeasurableSpace α] [Countable α] [MeasurableSingletonClass α] [Finite τ] [Fintype κ]
    {P : Ω → α} {E : Ω → τ → ℤ} (hP : Measurable P) (hEm : Measurable E) (hind : P ⟂ᵢ[μ] E)
    {V D : ℝ} (hE0 : ∀ b, ∫ ω, (E ω b : ℝ) ∂μ = 0)
    (hEE : ∀ b b', b ≠ b' → ∫ ω, (E ω b : ℝ) * E ω b' ∂μ = 0)
    (hE2 : ∀ b, ∫ ω, (E ω b : ℝ) ^ 2 ∂μ ≤ V) (hEL : ∀ b, MemLp (fun ω => (E ω b : ℝ)) 2 μ)
    (π : κ → τ) (hπ : Function.Injective π) (y : α → ℝ) (hy : MemLp (fun ω => y (P ω)) 2 μ)
    (c : α → κ → ℝ) (hc : ∀ p a, |c p a| ≤ D) :
    ∫ ω, (y (P ω) + ∑ a, c (P ω) a * E ω (π a)) ^ 2 ∂μ ≤
      ∫ ω, y (P ω) ^ 2 ∂μ + Fintype.card κ * (D ^ 2 * V) := by
  classical
  have hcm : ∀ a, MemLp (fun ω => c (P ω) a) ⊤ μ := fun a =>
    memLp_top_of_bound ((measurable_of_countable (fun p => c p a)).comp hP).aestronglyMeasurable
      D (Filter.Eventually.of_forall fun ω => by simpa [Real.norm_eq_abs] using hc (P ω) a)
  have hX : ∀ a, MemLp (fun ω => c (P ω) a * (E ω (π a) : ℝ)) 2 μ := fun a =>
    (hcm a).mul (hEL (π a))
  have hmul : ∀ (f : α → ℝ) (g : (τ → ℤ) → ℝ),
      ∫ ω, f (P ω) * g (E ω) ∂μ = (∫ ω, f (P ω) ∂μ) * ∫ ω, g (E ω) ∂μ :=
    integral_comp_mul_comp_of_indepFun hP hEm hind
  rw [integral_sq_add_of_integral_mul_eq_zero hy (memLp_finsetSum _ fun a _ => hX a),
    integral_sq_sum_of_uncorrelated _ _ hX]
  · gcongr
    calc ∑ a, ∫ ω, (c (P ω) a * E ω (π a)) ^ 2 ∂μ
        ≤ ∑ _a : κ, D ^ 2 * V := by
          refine Finset.sum_le_sum fun a _ => ?_
          have e := hmul (fun p => c p a ^ 2) (fun e => (e (π a) : ℝ) ^ 2)
          rw [show (fun ω => (c (P ω) a * E ω (π a)) ^ 2) =
            fun ω => c (P ω) a ^ 2 * (E ω (π a) : ℝ) ^ 2 by funext ω; ring, e]
          have hc2 : ∫ ω, c (P ω) a ^ 2 ∂μ ≤ D ^ 2 := by
            calc ∫ ω, c (P ω) a ^ 2 ∂μ ≤ ∫ _ω, D ^ 2 ∂μ := by
                  refine integral_mono_of_nonneg
                    (Filter.Eventually.of_forall fun ω => by positivity) (integrable_const _)
                    (Filter.Eventually.of_forall fun ω => ?_)
                  have := hc (P ω) a
                  nlinarith [abs_nonneg (c (P ω) a), sq_abs (c (P ω) a)]
              _ = D ^ 2 := by simp
          have hE2' : 0 ≤ ∫ ω, (E ω (π a) : ℝ) ^ 2 ∂μ := integral_nonneg fun ω => by positivity
          calc (∫ ω, c (P ω) a ^ 2 ∂μ) * ∫ ω, (E ω (π a) : ℝ) ^ 2 ∂μ
              ≤ D ^ 2 * ∫ ω, (E ω (π a) : ℝ) ^ 2 ∂μ := mul_le_mul_of_nonneg_right hc2 hE2'
            _ ≤ D ^ 2 * V := mul_le_mul_of_nonneg_left (hE2 _) (by positivity)
      _ = Fintype.card κ * (D ^ 2 * V) := by simp
  · intro a _ a' _ haa
    have e := hmul (fun p => c p a * c p a') (fun e => (e (π a) : ℝ) * e (π a'))
    rw [show (fun ω => c (P ω) a * (E ω (π a) : ℝ) * (c (P ω) a' * E ω (π a'))) =
      fun ω => c (P ω) a * c (P ω) a' * ((E ω (π a) : ℝ) * E ω (π a')) by funext ω; ring, e,
      hEE _ _ (hπ.ne haa), mul_zero]
  · simp only [Finset.mul_sum]
    rw [integral_finsetSum (f := fun a ω => y (P ω) * (c (P ω) a * E ω (π a))) _
      fun a _ => (hy.integrable_mul (hX a) :
        Integrable (fun ω => y (P ω) * (c (P ω) a * E ω (π a))) μ)]
    refine Finset.sum_eq_zero fun a _ => ?_
    have e := hmul (fun p => y p * c p a) (fun e => (e (π a) : ℝ))
    rw [show (fun ω => y (P ω) * (c (P ω) a * (E ω (π a) : ℝ))) =
      fun ω => y (P ω) * c (P ω) a * (E ω (π a) : ℝ) by funext ω; ring, e, hE0, mul_zero]

section Bounded

variable [IsProbabilityMeasure μ]

theorem memLp_of_abs_le {f : Ω → ℝ} (hf : AEStronglyMeasurable f μ) {C : ℝ}
    (h : ∀ ω, |f ω| ≤ C) (p : ENNReal) : MemLp f p μ :=
  MemLp.of_bound hf C (Filter.Eventually.of_forall fun ω => by simpa [Real.norm_eq_abs] using h ω)

theorem integral_sq_le_of_abs_le {f : Ω → ℝ} {C : ℝ} (h : ∀ ω, |f ω| ≤ C) :
    ∫ ω, f ω ^ 2 ∂μ ≤ C ^ 2 := by
  calc ∫ ω, f ω ^ 2 ∂μ ≤ ∫ _ω, C ^ 2 ∂μ := by
        refine integral_mono_of_nonneg (Filter.Eventually.of_forall fun ω => by positivity)
          (integrable_const _) (Filter.Eventually.of_forall fun ω => ?_)
        have := h ω
        nlinarith [abs_nonneg (f ω), sq_abs (f ω)]
    _ = C ^ 2 := by simp

end Bounded

end Torqus
