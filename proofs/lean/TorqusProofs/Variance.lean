/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Gates
public import Mathlib.Probability.Independence.Integration
public import Mathlib.MeasureTheory.Function.L2Space

/-!
# The variance of BlindRotate's and a gate's error

The average-case bounds `include/tfhe/utility/analysis/variance_noise.hpp`
computes. With the noise of the bootstrap key and of the key-switching key
random, independent of the rounds before it, mean `0`, pairwise uncorrelated and
of second moment at most `V` and `V'`, the second moment of `blindRotateErr`
(`BlindRotate.lean`) is at most `n * (2 * l * N * (B / 2)^2 * V + (1 + N) * ε^2)`,
and that of `gateTailErr` (`Gates.lean`) at most that plus
`N * t * (K / 2)^2 * V' + N * ε'^2`, `ε = 2^(q - b * l) / 2` and
`ε' = 2^(q - kb * t) / 2`. Errors are integers, in units of `2^-q`.

The key's noise needs nothing more. The decomposition's rounding errors are
determined by the noise before them, so that they are uncorrelated with each
other and with the error so far is a hypothesis, as in the paper
(Chillotti et al., Assumption 3.11, the Independence Heuristic). The rounding
errors' second moments need no hypothesis: each is at most `ε^2`.
-/

@[expose] public section

namespace Torqus

open MeasureTheory ProbabilityTheory

variable {Ω : Type*} [MeasurableSpace Ω] {μ : Measure Ω}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: what the results mention

Not C++ code: the rounds' inputs and rounding errors the hypotheses name.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

section Instances

variable {R : Type*} {N : ℕ}

/-- The discrete σ-algebra on the type `Trlwe R N`: every subset is measurable. -/
instance : MeasurableSpace (Trlwe R N) := ⊤

instance : MeasurableSingletonClass (Trlwe R N) := ⟨fun _ => MeasurableSpace.measurableSet_top⟩

instance [Countable R] : Countable (Trlwe R N) :=
  Function.Injective.countable (f := fun c : Trlwe R N => (c.a, c.b))
    (by rintro ⟨a, b⟩ ⟨a', b'⟩ h; simp only [Prod.mk.injEq] at h; rw [h.1, h.2])

end Instances

section Defs

variable {N l : ℕ}

/-- The TRLWE round `k` of `blindRotateAcc` decomposes: `rotate(acc, a_k) - acc`. -/
def blindRotateDiff [NeZero N] {n : ℕ} (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N) (word B l : ℕ)
    (tv : Trlwe (ZMod (2 ^ q)) N) (amount : Fin (n + 1) → ℕ)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (k : Fin n) : Trlwe (ZMod (2 ^ q)) N :=
  let acc := blindRotateAcc q P word B l tv amount bk k
  trlweSub (trlweRotate acc (amount ⟨k, by omega⟩)) acc

/-- The decomposition's rounding error of each coefficient of `c`:
`Sum.inl m` for `c.a m`, `Sum.inr j` for `c.b j`. -/
def trlweDigitRound (word q B b l : ℕ) (c : Trlwe (ZMod (2 ^ q)) N) : Fin N ⊕ Fin N → ℤ :=
  Sum.elim (fun m => gadgetDigitRound word q B b l (c.a m).val)
    (fun j => gadgetDigitRound word q B b l (c.b j).val)

/-- The bootstrap key's TRGSWs and their noise for the rounds before `k`. -/
def roundsBefore {n : ℕ} {R : Type*} (bk : Fin n → Trgsw R N l)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) (k : Fin n) :
    Fin k → Trgsw R N l × (Fin (2 * l) → Fin N → ℤ) :=
  fun i => (bk ⟨i, i.isLt.trans k.isLt⟩, E ⟨i, i.isLt.trans k.isLt⟩)

end Defs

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

private theorem integral_sq_add_of_integral_mul_eq_zero {X Y : Ω → ℝ} (hX : MemLp X 2 μ)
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

private theorem integral_sq_sum_of_uncorrelated {ι : Type*} (s : Finset ι) (X : ι → Ω → ℝ)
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
private theorem integral_comp_mul_comp_of_indepFun {α β : Type*} [MeasurableSpace α] [Countable α]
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
private theorem integral_sq_add_noise_le [IsProbabilityMeasure μ] {α τ κ : Type*}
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

section Negacyclic

variable {N : ℕ}

/-- Coefficient `k` of `negacyclicMul a b` is `∑ j, ncCol a k j * b j`. -/
private def ncCol (a : Fin N → ℤ) (k j : Fin N) : ℤ :=
  ∑ i : Fin N, if (i : ℕ) + j = k then a i else if (i : ℕ) + j = k + N then -a i else 0

private theorem negacyclicMul_eq_sum_ncCol (a b : Fin N → ℤ) (k : Fin N) :
    negacyclicMul a b k = ∑ j, ncCol a k j * b j := by
  simp only [negacyclicMul, ncCol, Finset.sum_mul]
  rw [Finset.sum_comm]
  refine Finset.sum_congr rfl fun i _ => Finset.sum_congr rfl fun j _ => ?_
  split_ifs <;> ring

private theorem abs_ncCol_le (a : Fin N → ℤ) {x : ℤ} (hx : 0 ≤ x) (ha : ∀ i, |a i| ≤ x)
    (k j : Fin N) :
    |ncCol a k j| ≤ x := by
  have hN : 0 < N := Fin.pos k
  let i0 : Fin N := ⟨(k + N - j) % N, Nat.mod_lt _ hN⟩
  rw [ncCol, Finset.sum_eq_single i0]
  · split_ifs <;> simp [abs_neg, ha, hx]
  · intro i _ hi
    have hne : (i : ℕ) ≠ i0 := fun h => hi (Fin.ext h)
    have := i.isLt; have := j.isLt; have := k.isLt
    have h1 : (i : ℕ) + j ≠ k := by
      intro h; apply hne; simp only [i0]; rw [show (k : ℕ) + N - j = i + N by omega,
        Nat.add_mod_right, Nat.mod_eq_of_lt i.isLt]
    have h2 : (i : ℕ) + j ≠ k + N := by
      intro h; apply hne; simp only [i0]; rw [show (k : ℕ) + N - j = i by omega,
        Nat.mod_eq_of_lt i.isLt]
    simp [h1, h2]
  · simp

end Negacyclic

section RoundVar

variable {N : ℕ} [IsProbabilityMeasure μ]

private theorem memLp_of_abs_le {f : Ω → ℝ} (hf : AEStronglyMeasurable f μ) {C : ℝ}
    (h : ∀ ω, |f ω| ≤ C) (p : ENNReal) : MemLp f p μ :=
  MemLp.of_bound hf C (Filter.Eventually.of_forall fun ω => by simpa [Real.norm_eq_abs] using h ω)

private theorem integral_sq_le_of_abs_le {f : Ω → ℝ} {C : ℝ} (h : ∀ ω, |f ω| ≤ C) :
    ∫ ω, f ω ^ 2 ∂μ ≤ C ^ 2 := by
  calc ∫ ω, f ω ^ 2 ∂μ ≤ ∫ _ω, C ^ 2 ∂μ := by
        refine integral_mono_of_nonneg (Filter.Eventually.of_forall fun ω => by positivity)
          (integrable_const _) (Filter.Eventually.of_forall fun ω => ?_)
        have := h ω
        nlinarith [abs_nonneg (f ω), sq_abs (f ω)]
    _ = C ^ 2 := by simp

/-- `ρ (inr j) - ∑ m, ncCol s j m * ρ (inl m)`, `extProdRound`'s shape, with the
`ρ`s pairwise uncorrelated and at most `ε`: second moment at most `(1 + N) ε^2`. -/
private theorem integral_sq_round_le {ρ : Ω → Fin N ⊕ Fin N → ℤ} (hρm : Measurable ρ) {ε : ℝ}
    (hε : ∀ ω x, |(ρ ω x : ℝ)| ≤ ε)
    (hρρ : ∀ x y, x ≠ y → ∫ ω, (ρ ω x : ℝ) * ρ ω y ∂μ = 0) (s : Fin N → ℤ)
    (hs : ∀ j, |s j| ≤ 1) (j : Fin N) :
    ∫ ω, ((ρ ω (.inr j) : ℝ) - ∑ m, (ncCol s j m : ℝ) * ρ ω (.inl m)) ^ 2 ∂μ ≤
      (1 + N) * ε ^ 2 := by
  have hm : ∀ x, AEStronglyMeasurable (fun ω => (ρ ω x : ℝ)) μ := fun x =>
    ((measurable_of_countable (fun e : Fin N ⊕ Fin N → ℤ => (e x : ℝ))).comp
      hρm).aestronglyMeasurable
  have hL : ∀ x, MemLp (fun ω => (ρ ω x : ℝ)) 2 μ := fun x => memLp_of_abs_le (hm x) (hε · x) 2
  have hc : ∀ m, |(ncCol s j m : ℝ)| ≤ 1 := fun m => by
    exact_mod_cast abs_ncCol_le s zero_le_one hs j m
  have hX : ∀ m, MemLp (fun ω => -((ncCol s j m : ℝ) * ρ ω (.inl m))) 2 μ := fun m =>
    ((hL (.inl m)).const_mul _).neg
  have e : (fun ω => ((ρ ω (.inr j) : ℝ) - ∑ m, (ncCol s j m : ℝ) * ρ ω (.inl m)) ^ 2) =
      fun ω => ((ρ ω (.inr j) : ℝ) + ∑ m, -((ncCol s j m : ℝ) * ρ ω (.inl m))) ^ 2 := by
    funext ω; rw [Finset.sum_neg_distrib, sub_eq_add_neg]
  rw [e, integral_sq_add_of_integral_mul_eq_zero (hL _) (memLp_finsetSum _ fun m _ => hX m),
    integral_sq_sum_of_uncorrelated _ _ hX]
  · have h1 := integral_sq_le_of_abs_le (μ := μ) (hε · (.inr j))
    have h2 : ∑ m, ∫ ω, (-((ncCol s j m : ℝ) * ρ ω (.inl m))) ^ 2 ∂μ ≤ ∑ _m : Fin N, ε ^ 2 := by
      refine Finset.sum_le_sum fun m _ => integral_sq_le_of_abs_le fun ω => ?_
      rw [abs_neg, abs_mul]
      calc |(ncCol s j m : ℝ)| * |(ρ ω (.inl m) : ℝ)| ≤ 1 * ε :=
            mul_le_mul (hc m) (hε ω _) (abs_nonneg _) zero_le_one
        _ = ε := one_mul ε
    simp only [Finset.sum_const, Finset.card_univ, Fintype.card_fin, nsmul_eq_mul] at h2
    linarith
  · intro m _ m' _ hmm
    rw [show (fun ω => -((ncCol s j m : ℝ) * ρ ω (.inl m)) * -((ncCol s j m' : ℝ) * ρ ω (.inl m')))
      = fun ω => ((ncCol s j m : ℝ) * ncCol s j m') * ((ρ ω (.inl m) : ℝ) * ρ ω (.inl m')) by
        funext ω; ring, integral_const_mul,
      hρρ _ _ (fun h => hmm (Sum.inl_injective h)), mul_zero]
  · simp only [Finset.mul_sum]
    rw [integral_finsetSum (f := fun m ω => (ρ ω (.inr j) : ℝ) * -((ncCol s j m : ℝ) *
      ρ ω (.inl m))) _ fun m _ => ((hL _).integrable_mul (hX m) : Integrable (fun ω =>
        (ρ ω (.inr j) : ℝ) * -((ncCol s j m : ℝ) * ρ ω (.inl m))) μ)]
    refine Finset.sum_eq_zero fun m _ => ?_
    rw [show (fun ω => (ρ ω (.inr j) : ℝ) * -((ncCol s j m : ℝ) * ρ ω (.inl m))) =
      fun ω => -(ncCol s j m : ℝ) * ((ρ ω (.inr j) : ℝ) * ρ ω (.inl m)) by funext ω; ring,
      integral_const_mul, hρρ _ _ Sum.inr_ne_inl, mul_zero]

/-- With each `ρ x` uncorrelated with `X`, so is `extProdRound`'s shape. -/
private theorem integral_mul_round_eq_zero {ρ : Ω → Fin N ⊕ Fin N → ℤ} (hρm : Measurable ρ) {ε : ℝ}
    (hε : ∀ ω x, |(ρ ω x : ℝ)| ≤ ε) {X : Ω → ℝ} (hX : MemLp X 2 μ)
    (hρX : ∀ x, ∫ ω, (ρ ω x : ℝ) * X ω ∂μ = 0) (s : Fin N → ℤ) (j : Fin N) :
    ∫ ω, X ω * ((ρ ω (.inr j) : ℝ) - ∑ m, (ncCol s j m : ℝ) * ρ ω (.inl m)) ∂μ = 0 := by
  have hL : ∀ x, MemLp (fun ω => (ρ ω x : ℝ)) 2 μ := fun x => memLp_of_abs_le
    ((measurable_of_countable (fun e : Fin N ⊕ Fin N → ℤ => (e x : ℝ))).comp
      hρm).aestronglyMeasurable (hε · x) 2
  have hI : ∀ x, Integrable (fun ω => (ρ ω x : ℝ) * X ω) μ := fun x => (hL x).integrable_mul hX
  have e : (fun ω => X ω * ((ρ ω (.inr j) : ℝ) - ∑ m, (ncCol s j m : ℝ) * ρ ω (.inl m))) =
      fun ω => (ρ ω (.inr j) : ℝ) * X ω -
        ∑ m, (ncCol s j m : ℝ) * ((ρ ω (.inl m) : ℝ) * X ω) := by
    funext ω; rw [mul_sub, Finset.mul_sum]; congr 1
    · ring
    · exact Finset.sum_congr rfl fun m _ => by ring
  rw [e, integral_sub (hI _) (integrable_finsetSum _ fun m _ => (hI _).const_mul _),
    integral_finsetSum _ fun m _ => (hI _).const_mul _, hρX]
  simp [integral_const_mul, hρX]

end RoundVar

section BlindRotateVar

variable {N l : ℕ}

/-- The TRGSW row `Sum.inl i` (`rowA i`) or `Sum.inr i` (`rowB i`). -/
private def gadgetRow : Fin l ⊕ Fin l → Fin (2 * l) := Sum.elim Trgsw.rowA Trgsw.rowB

/-- What multiplies row `gadgetRow a.1`'s noise coefficient `a.2` in coefficient
`k` of `extProdNoise`. -/
private def extProdCoef (word q B l : ℕ) (c : Trlwe (ZMod (2 ^ q)) N) (k : Fin N)
    (a : (Fin l ⊕ Fin l) × Fin N) : ℤ :=
  ncCol (Sum.elim (fun i : Fin l => gadgetRepr word q B l c.a i)
    (fun i : Fin l => gadgetRepr word q B l c.b i) a.1) k a.2

private theorem extProdNoise_eq_sum (word q B : ℕ) (c : Trlwe (ZMod (2 ^ q)) N)
    (E : Fin (2 * l) → Fin N → ℤ) (k : Fin N) :
    extProdNoise word q B l c E k =
      ∑ a : (Fin l ⊕ Fin l) × Fin N, extProdCoef word q B l c k a * E (gadgetRow a.1) a.2 := by
  simp only [extProdNoise, negacyclicMul_eq_sum_ncCol, Finset.sum_add_distrib]
  rw [Fintype.sum_prod_type, Fintype.sum_sum_type]
  simp [extProdCoef, gadgetRow]

private theorem gadgetRow_pair_injective :
    Function.Injective (fun a : (Fin l ⊕ Fin l) × Fin N => (gadgetRow a.1, a.2)) := by
  rintro ⟨x, m⟩ ⟨x', m'⟩ h
  simp only [Prod.mk.injEq] at h
  obtain ⟨h1, rfl⟩ := h
  congr 1
  cases x <;> cases x' <;> simp [gadgetRow, Trgsw.rowA, Trgsw.rowB, Fin.ext_iff] at h1 ⊢ <;> omega

private theorem abs_extProdCoef_le {word q B b : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q)
    (hq : q ≤ word) (c : Trlwe (ZMod (2 ^ q)) N) (k : Fin N) (a : (Fin l ⊕ Fin l) × Fin N) :
    |extProdCoef word q B l c k a| ≤ ((B / 2 : ℕ) : ℤ) := by
  rcases a with ⟨x, m⟩
  apply abs_ncCol_le _ (Nat.cast_nonneg _)
  intro i
  cases x <;> exact gadgetDigit_abs_le hB hb hl hq _ _

private theorem rotate_eq_sign [NeZero N] (m : ℕ) (j : Fin N) :
    ∃ (i : Fin N) (σ : ℤ), σ ^ 2 = 1 ∧ ∀ p : Fin N → ℤ, rotate p m j = σ * p i := by
  refine ⟨⟨((j : ℕ) + 2 * N - m % (2 * N)) % N, Nat.mod_lt _ (NeZero.pos N)⟩,
    if (((j : ℕ) + 2 * N - m % (2 * N)) % N + m % (2 * N)) / N % 2 = 1 then -1 else 1,
    by split_ifs <;> norm_num, fun p => ?_⟩
  simp only [rotate]
  split_ifs <;> ring

private theorem blindRotateAcc_congr [NeZero N] {n : ℕ} (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N)
    (word B : ℕ) (tv : Trlwe (ZMod (2 ^ q)) N) (amount : Fin (n + 1) → ℕ)
    {bk bk' : Fin n → Trgsw (ZMod (2 ^ q)) N l} (k : ℕ)
    (h : ∀ i : Fin n, (i : ℕ) < k → bk i = bk' i) :
    blindRotateAcc q P word B l tv amount bk k = blindRotateAcc q P word B l tv amount bk' k := by
  induction k with
  | zero => rfl
  | succ k ih =>
    simp only [blindRotateAcc]
    rw [ih (fun i hi => h i (by omega))]
    split_ifs with hk
    · rw [h ⟨k, hk⟩ (by simp)]
    · rfl

private theorem blindRotateErr_congr [NeZero N] {n : ℕ} (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N)
    (word B b : ℕ) (s : Fin N → ℤ) (tv : Trlwe (ZMod (2 ^ q)) N) (amount : Fin (n + 1) → ℕ)
    (z : Fin n → ℕ) {bk bk' : Fin n → Trgsw (ZMod (2 ^ q)) N l}
    {E E' : Fin n → Fin (2 * l) → Fin N → ℤ} (k : ℕ)
    (h : ∀ i : Fin n, (i : ℕ) < k → bk i = bk' i ∧ E i = E' i) :
    blindRotateErr q P word B b l s tv amount z bk E k =
      blindRotateErr q P word B b l s tv amount z bk' E' k := by
  induction k with
  | zero => rfl
  | succ k ih =>
    simp only [blindRotateErr]
    rw [ih (fun i hi => h i (by omega)),
      blindRotateAcc_congr q P word B tv amount k (fun i hi => (h i (by omega)).1)]
    split_ifs with hk
    · rw [(h ⟨k, hk⟩ (by simp)).2]
    · rfl

end BlindRotateVar

section BlindRotateMain

variable {N l : ℕ} [IsProbabilityMeasure μ]

private theorem extProdRound_eq (word q B b : ℕ) (s : Fin N → ℤ) (d : Trlwe (ZMod (2 ^ q)) N)
    (j : Fin N) :
    (extProdRound word q B b l s d j : ℝ) = (trlweDigitRound word q B b l d (.inr j) : ℝ) -
      ∑ m, (ncCol s j m : ℝ) * trlweDigitRound word q B b l d (.inl m) := by
  simp only [extProdRound, negacyclicMul_eq_sum_ncCol, trlweDigitRound, Sum.elim_inl,
    Sum.elim_inr]
  push_cast; rfl

private theorem abs_trlweDigitRound_le {word q B b : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b)
    (hl : b * l ≤ q) (hq : q ≤ word) (d : Trlwe (ZMod (2 ^ q)) N) (x : Fin N ⊕ Fin N) :
    |(trlweDigitRound word q B b l d x : ℝ)| ≤ (2 : ℝ) ^ (q - b * l) / 2 := by
  have h : 2 * |trlweDigitRound word q B b l d x| ≤ 2 ^ (q - b * l) := by
    cases x <;> exact gadgetDigitRound_abs hB hb hl hq _
  have h' : (2 : ℝ) * |(trlweDigitRound word q B b l d x : ℝ)| ≤ (2 : ℝ) ^ (q - b * l) := by
    exact_mod_cast h
  linarith

private theorem blindRotateErr_sq_aux [NeZero N] {n word q B b : ℕ}
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
    (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1) (tv : Trlwe (ZMod (2 ^ q)) N)
    (amount : Fin (n + 1) → ℕ) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Ω → Fin n → Trgsw (ZMod (2 ^ q)) N l) (E : Ω → Fin n → Fin (2 * l) → Fin N → ℤ)
    (hbk : Measurable bk) (hEm : Measurable E) {V : ℝ}
    (hind : ∀ k, (fun ω => roundsBefore (bk ω) (E ω) k) ⟂ᵢ[μ] fun ω => E ω k)
    (hE0 : ∀ k r m, ∫ ω, (E ω k r m : ℝ) ∂μ = 0)
    (hEE : ∀ k r m r' m', (r, m) ≠ (r', m') → ∫ ω, (E ω k r m : ℝ) * E ω k r' m' ∂μ = 0)
    (hE2 : ∀ k r m, ∫ ω, (E ω k r m : ℝ) ^ 2 ∂μ ≤ V)
    (hEL : ∀ k r m, MemLp (fun ω => (E ω k r m : ℝ)) 2 μ)
    (hρρ : ∀ k x y, x ≠ y → ∫ ω,
      (trlweDigitRound word q B b l (blindRotateDiff q P word B l tv amount (bk ω) k) x : ℝ) *
        trlweDigitRound word q B b l (blindRotateDiff q P word B l tv amount (bk ω) k) y ∂μ = 0)
    (hρe : ∀ (k : Fin n) x j, ∫ ω,
      (trlweDigitRound word q B b l (blindRotateDiff q P word B l tv amount (bk ω) k) x : ℝ) *
        blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k j ∂μ = 0)
    (k : ℕ) (hk : k ≤ n) (j : Fin N) :
    MemLp (fun ω => (blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k j : ℝ)) 2 μ ∧
    ∫ ω, (blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k j : ℝ) ^ 2 ∂μ ≤
      k * (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) +
        (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) := by
  induction k generalizing j with
  | zero => simp [blindRotateErr]
  | succ k ih =>
    have hkn : k < n := by omega
    let kk : Fin n := ⟨k, hkn⟩
    have hkk : (⟨k, hkn⟩ : Fin n) = kk := rfl
    let dflt : Trgsw (ZMod (2 ^ q)) N l := fun _ => ⟨0, 0⟩
    let bkOf : (Fin kk → Trgsw (ZMod (2 ^ q)) N l × (Fin (2 * l) → Fin N → ℤ)) →
        Fin n → Trgsw (ZMod (2 ^ q)) N l :=
      fun p i => if h : (i : ℕ) < k then (p ⟨i, h⟩).1 else dflt
    let EOf : (Fin kk → Trgsw (ZMod (2 ^ q)) N l × (Fin (2 * l) → Fin N → ℤ)) →
        Fin n → Fin (2 * l) → Fin N → ℤ :=
      fun p i => if h : (i : ℕ) < k then (p ⟨i, h⟩).2 else 0
    let Pk : Ω → Fin kk → Trgsw (ZMod (2 ^ q)) N l × (Fin (2 * l) → Fin N → ℤ) :=
      fun ω => roundsBefore (bk ω) (E ω) kk
    have hW : Measurable (fun ω => (bk ω, E ω)) := hbk.prodMk hEm
    have hP : Measurable Pk :=
      (measurable_of_countable (fun w : (Fin n → Trgsw (ZMod (2 ^ q)) N l) ×
        (Fin n → Fin (2 * l) → Fin N → ℤ) => roundsBefore w.1 w.2 kk)).comp hW
    let Ef : Ω → Fin (2 * l) × Fin N → ℤ := fun ω b => E ω kk b.1 b.2
    have hEf : Measurable Ef := (measurable_of_countable
      (fun e : Fin n → Fin (2 * l) → Fin N → ℤ => fun b : Fin (2 * l) × Fin N =>
        e kk b.1 b.2)).comp hEm
    have hindF : Pk ⟂ᵢ[μ] Ef := (hind kk).comp measurable_id (measurable_of_countable
      (fun e : Fin (2 * l) → Fin N → ℤ => fun b : Fin (2 * l) × Fin N => e b.1 b.2))
    have hbkOf : ∀ ω (i : Fin n), (i : ℕ) < k → bkOf (Pk ω) i = bk ω i := by
      intro ω i hi; simp [bkOf, Pk, roundsBefore, hi]
    have hEOf : ∀ ω (i : Fin n), (i : ℕ) < k → EOf (Pk ω) i = E ω i := by
      intro ω i hi; simp [EOf, Pk, roundsBefore, hi]
    let accOf := fun p => blindRotateAcc q P word B l tv amount (bkOf p) k
    let dOf := fun p => trlweSub (trlweRotate (accOf p) (amount ⟨k, by omega⟩)) (accOf p)
    let errOf := fun p => blindRotateErr q P word B b l s tv amount z (bkOf p) (EOf p) k
    have hd : ∀ ω, dOf (Pk ω) = blindRotateDiff q P word B l tv amount (bk ω) kk := by
      intro ω
      simp only [dOf, accOf, blindRotateDiff,
        blindRotateAcc_congr q P word B tv amount k (hbkOf ω)]
      rfl
    have herr : ∀ ω, errOf (Pk ω) = blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k :=
      fun ω => blindRotateErr_congr q P word B b s tv amount z k
        (fun i hi => ⟨hbkOf ω i hi, hEOf ω i hi⟩)
    obtain ⟨i', σ, hσ, hrot⟩ := rotate_eq_sign (N := N) (amount ⟨k, by omega⟩ * z kk) j
    let y := fun p => (σ : ℝ) * errOf p i' +
      (z kk : ℝ) * (extProdRound word q B b l s (dOf p) j : ℝ)
    let c := fun p (a : (Fin l ⊕ Fin l) × Fin N) => (extProdCoef word q B l (dOf p) j a : ℝ)
    let π := fun a : (Fin l ⊕ Fin l) × Fin N => (gadgetRow a.1, a.2)
    have heq : ∀ ω, (blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) (k + 1) j : ℝ) =
        y (Pk ω) + ∑ a, c (Pk ω) a * Ef ω (π a) := by
      intro ω
      simp only [y, c, Ef, π, herr, hd]
      simp only [blindRotateErr, dite_eq_left hkn, extProdNoise_eq_sum, blindRotateDiff, hkk]
      rw [hrot]
      push_cast
      ring
    -- the rounding error of round `k`
    let ρ : Ω → Fin N ⊕ Fin N → ℤ := fun ω =>
      trlweDigitRound word q B b l (blindRotateDiff q P word B l tv amount (bk ω) kk)
    have hρm : Measurable ρ := (measurable_of_countable (fun bk' : Fin n →
      Trgsw (ZMod (2 ^ q)) N l => trlweDigitRound word q B b l
        (blindRotateDiff q P word B l tv amount bk' kk))).comp hbk
    have hρε : ∀ ω x, |(ρ ω x : ℝ)| ≤ (2 : ℝ) ^ (q - b * l) / 2 := fun ω x =>
      abs_trlweDigitRound_le hB hb hl hq _ x
    let R : Ω → ℝ := fun ω =>
      (extProdRound word q B b l s (blindRotateDiff q P word B l tv amount (bk ω) kk) j : ℝ)
    have hR : ∀ ω, R ω = (ρ ω (.inr j) : ℝ) - ∑ m, (ncCol s j m : ℝ) * ρ ω (.inl m) :=
      fun ω => extProdRound_eq word q B b s _ j
    have hRL : MemLp R 2 μ := by
      have : R = fun ω => (ρ ω (.inr j) : ℝ) - ∑ m, (ncCol s j m : ℝ) * ρ ω (.inl m) :=
        funext hR
      rw [this]
      have hL : ∀ x, MemLp (fun ω => (ρ ω x : ℝ)) 2 μ := fun x => memLp_of_abs_le
        ((measurable_of_countable (fun e : Fin N ⊕ Fin N → ℤ => (e x : ℝ))).comp
          hρm).aestronglyMeasurable (hρε · x) 2
      exact (hL _).sub (memLp_finsetSum _ fun m _ => (hL _).const_mul _)
    obtain ⟨hL', hI'⟩ := ih (by omega) i'
    have hyω : ∀ ω, y (Pk ω) = (σ : ℝ) *
        (blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k i' : ℝ) + (z kk : ℝ) * R ω := by
      intro ω; simp only [y, R, herr, hd]
    have hyL : MemLp (fun ω => y (Pk ω)) 2 μ := by
      rw [show (fun ω => y (Pk ω)) = fun ω => (σ : ℝ) *
        (blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k i' : ℝ) + (z kk : ℝ) * R ω
        from funext hyω]
      exact (hL'.const_mul _).add (hRL.const_mul _)
    have hcb : ∀ p a, |c p a| ≤ ((B / 2 : ℕ) : ℝ) := fun p a => by
      have h := abs_extProdCoef_le hB hb hl hq (dOf p) j a
      change |((extProdCoef word q B l (dOf p) j a : ℤ) : ℝ)| ≤ _
      rw [← Int.cast_abs]
      have h' : ((|extProdCoef word q B l (dOf p) j a| : ℤ) : ℝ) ≤ (((B / 2 : ℕ) : ℤ) : ℝ) :=
        Int.cast_le.mpr h
      rwa [Int.cast_natCast] at h'
    have hcm : ∀ a, MemLp (fun ω => c (Pk ω) a) ⊤ μ := fun a =>
      memLp_top_of_bound ((measurable_of_countable (fun p => c p a)).comp hP).aestronglyMeasurable
        _ (Filter.Eventually.of_forall fun ω => by simpa [Real.norm_eq_abs] using hcb (Pk ω) a)
    have hfun : (fun ω => (blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) (k + 1) j : ℝ))
        = fun ω => y (Pk ω) + ∑ a, c (Pk ω) a * Ef ω (π a) := funext heq
    refine ⟨?_, ?_⟩
    · rw [hfun]
      exact hyL.add (memLp_finsetSum _ fun a _ => (hcm a).mul (hEL kk (π a).1 (π a).2))
    · have hcore := integral_sq_add_noise_le (μ := μ) hP hEf hindF (V := V)
        (D := ((B / 2 : ℕ) : ℝ)) (fun b => hE0 kk b.1 b.2)
        (fun b b' hbb => hEE kk b.1 b.2 b'.1 b'.2 hbb) (fun b => hE2 kk b.1 b.2)
        (fun b => hEL kk b.1 b.2) π gadgetRow_pair_injective y hyL c hcb
      have hy2 : ∫ ω, y (Pk ω) ^ 2 ∂μ ≤ k * (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) +
          (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) +
            (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2 := by
        rw [show (fun ω => y (Pk ω) ^ 2) = fun ω => ((σ : ℝ) *
          (blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k i' : ℝ) +
            (z kk : ℝ) * R ω) ^ 2 from funext fun ω => by rw [hyω],
          integral_sq_add_of_integral_mul_eq_zero (hL'.const_mul _) (hRL.const_mul _)]
        · have hσ' : (σ : ℝ) ^ 2 = 1 := by exact_mod_cast hσ
          have e1 : (fun ω => ((σ : ℝ) *
              (blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k i' : ℝ)) ^ 2) =
              fun ω => (blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k i' : ℝ) ^ 2 := by
            funext ω; rw [mul_pow, hσ', one_mul]
          have e2 : (fun ω => ((z kk : ℝ) * R ω) ^ 2) = fun ω => (z kk : ℝ) ^ 2 * R ω ^ 2 := by
            funext ω; ring
          rw [e1, e2, integral_const_mul]
          have hR2 : ∫ ω, R ω ^ 2 ∂μ ≤ (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2 := by
            rw [show (fun ω => R ω ^ 2) = fun ω => ((ρ ω (.inr j) : ℝ) -
              ∑ m, (ncCol s j m : ℝ) * ρ ω (.inl m)) ^ 2 from funext fun ω => by rw [hR]]
            exact integral_sq_round_le hρm hρε (hρρ kk) s hs j
          have hz2 : (z kk : ℝ) ^ 2 ≤ 1 := by
            have : (z kk : ℝ) ≤ 1 := by exact_mod_cast hz kk
            nlinarith [Nat.cast_nonneg (α := ℝ) (z kk)]
          have hR0 : 0 ≤ ∫ ω, R ω ^ 2 ∂μ := integral_nonneg fun ω => by positivity
          have := mul_le_of_le_one_left hR0 hz2
          linarith
        · rw [show (fun ω => (σ : ℝ) *
            (blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k i' : ℝ) *
              ((z kk : ℝ) * R ω)) = fun ω => ((σ : ℝ) * z kk) *
              ((blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k i' : ℝ) *
                ((ρ ω (.inr j) : ℝ) - ∑ m, (ncCol s j m : ℝ) * ρ ω (.inl m))) from
            funext fun ω => by rw [hR]; ring, integral_const_mul,
            integral_mul_round_eq_zero hρm hρε hL' (fun x => hρe kk x i') s j, mul_zero]
      rw [show (fun ω => (blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) (k + 1) j :
        ℝ) ^ 2) = fun ω => (y (Pk ω) + ∑ a, c (Pk ω) a * Ef ω (π a)) ^ 2 from
          funext fun ω => by rw [heq ω]]
      have hcard : (Fintype.card ((Fin l ⊕ Fin l) × Fin N) : ℝ) = 2 * l * N := by
        push_cast [Fintype.card_prod, Fintype.card_sum, Fintype.card_fin]; ring
      rw [hcard] at hcore
      push_cast
      linarith [hcore, hy2]

end BlindRotateMain

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

section Results

variable {N l : ℕ} [IsProbabilityMeasure μ]

/-- BlindRotate's error, the bootstrap key `bk` and its rows' noise `E` random:
with `bk i` a TRGSW of `z i ≤ 1` whose rows' noise is `E i` (as in
`trlwePhase_blindRotate`; here only `blindRotateErr` is used), and

* `hind`: round `k`'s noise `E k` independent of the TRGSWs and noise of the
  rounds before it, as the key generation draws each noise afresh,
* `hE0`, `hEE`, `hE2`: its coefficients mean `0`, pairwise uncorrelated, of
  second moment at most `V`,
* `hρρ`, `hρe` (the Independence Heuristic): the rounding errors of the
  decomposition in round `k` pairwise uncorrelated and uncorrelated with each
  coefficient of the error after the rounds before it,

each coefficient's second moment is at most
`n * (2 * l * N * (B / 2)^2 * V + (1 + N) * ε^2)`, `ε = 2^(q - b * l) / 2`:
`VarianceNoisePolicy<BlindRotate>`'s `n * cmux_vartheta`. -/
theorem integral_blindRotateErr_sq_le [NeZero N] {n word q B b : ℕ}
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
    (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1) (tv : Trlwe (ZMod (2 ^ q)) N)
    (amount : Fin (n + 1) → ℕ) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Ω → Fin n → Trgsw (ZMod (2 ^ q)) N l) (E : Ω → Fin n → Fin (2 * l) → Fin N → ℤ)
    (hbk : Measurable bk) (hEm : Measurable E) {V : ℝ}
    (hind : ∀ k, (fun ω => roundsBefore (bk ω) (E ω) k) ⟂ᵢ[μ] fun ω => E ω k)
    (hE0 : ∀ k r m, ∫ ω, (E ω k r m : ℝ) ∂μ = 0)
    (hEE : ∀ k r m r' m', (r, m) ≠ (r', m') → ∫ ω, (E ω k r m : ℝ) * E ω k r' m' ∂μ = 0)
    (hE2 : ∀ k r m, ∫ ω, (E ω k r m : ℝ) ^ 2 ∂μ ≤ V)
    (hEL : ∀ k r m, MemLp (fun ω => (E ω k r m : ℝ)) 2 μ)
    (hρρ : ∀ k x y, x ≠ y → ∫ ω,
      (trlweDigitRound word q B b l (blindRotateDiff q P word B l tv amount (bk ω) k) x : ℝ) *
        trlweDigitRound word q B b l (blindRotateDiff q P word B l tv amount (bk ω) k) y ∂μ = 0)
    (hρe : ∀ (k : Fin n) x j, ∫ ω,
      (trlweDigitRound word q B b l (blindRotateDiff q P word B l tv amount (bk ω) k) x : ℝ) *
        blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k j ∂μ = 0)
    (j : Fin N) :
    ∫ ω, (blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) n j : ℝ) ^ 2 ∂μ ≤
      n * (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) +
        (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) :=
  (blindRotateErr_sq_aux hB hb hl hq P s hs tv amount z hz bk E hbk hEm hind hE0 hEE hE2 hEL
    hρρ hρe n le_rfl j).2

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
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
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
  have hbr := blindRotateErr_sq_aux (μ := μ) hB hb hl hq P (fun j => (s j : ℤ))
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
    have h := keySwitchDigitRound_abs hK hkb ht hq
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
    have h := keySwitchDigit_abs_le hK hkb ht hq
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
  rw [show (fun ω => (gateTailErr q P word B b l K kb t s z combined (bk ω) (E ω) (E' ω) : ℝ) ^ 2)
    = fun ω => (y (W ω) + ∑ a, c (W ω) a * Ef ω (id a)) ^ 2 from funext fun ω => by rw [heq ω]]
  have hcard : (Fintype.card (Fin N × Fin t) : ℝ) = N * t := by
    push_cast [Fintype.card_prod, Fintype.card_fin]; ring
  rw [hcard] at hcore
  simp only [ε'] at hy2
  linarith [hcore, hy2]

end Results

end Torqus
