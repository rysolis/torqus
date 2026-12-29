/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Bootstrap.BlindRotate
public import TorqusProofs.Variance.Probability

/-!
# The variance of the TRLWE operations' and BlindRotate's error

The average-case bounds `include/torqus/utility/analysis/variance_noise.hpp`
computes. `Add` and `Sub` of uncorrelated errors add their second moments.
With a TRGSW's noise random, independent of what came before, mean `0`,
pairwise uncorrelated and of second moment at most `V`, the external product
adds at most `vartheta = 2 * l * N * (B / 2)^2 * V + (1 + N) * ε^2` to the
error so far, `ε = 2^(q - b * l) / 2`; so `ExternalProduct` gives at most
`v + vartheta` and `CMux` at most `max v0 v1 + vartheta`. `BlindRotate` is `n`
CMuxes, so the second moment of `blindRotateErr` (`Bootstrap/BlindRotate.lean`) is at
most `n * vartheta`. Errors are integers, in units of `2^-q`.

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

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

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
  cases x <;> exact gadgetDigit_abs_le ⟨hB, hb, hl, hq⟩ _ _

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
    cases x <;> exact gadgetDigitRound_abs ⟨hB, hb, hl, hq⟩ _
  have h' : (2 : ℝ) * |(trlweDigitRound word q B b l d x : ℝ)| ≤ (2 : ℝ) ^ (q - b * l) := by
    exact_mod_cast h
  linarith

/-- `rotate p 0` is `p`. -/
private theorem rotate_zero_eq [NeZero N] (p : Fin N → ℤ) : rotate p 0 = p := by
  funext i
  have hi := i.isLt
  simp only [rotate, Nat.zero_mod, add_zero]
  simp only [Nat.sub_zero, show (i : ℕ) + 2 * N = i + N * 2 by ring, Nat.add_mul_mod_self_left,
    Nat.mod_eq_of_lt hi, Nat.div_eq_of_lt hi]
  simp

/-- `y` plus the external product's new error on `d`, `extProdNoise` plus
`μm * extProdRound`, with `d` and `y` determined by `P`, the TRGSW's noise `E`
independent of `P`, and the rounding errors uncorrelated with each other and
with `y`: square integrable, second moment at most `E[y^2]` plus
`2 * l * N * (B / 2)^2 * V + (1 + N) * ε^2`. -/
theorem extProdErr_memLp_and_sq_le {α : Type*} [MeasurableSpace α] [Countable α]
    [MeasurableSingletonClass α] {word q B b μm : ℕ} (hG : GadgetParams word q B b l)
    (hμ : μm ≤ 1) (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1)
    {P : Ω → α} (hP : Measurable P) {E : Ω → Fin (2 * l) → Fin N → ℤ} (hEm : Measurable E)
    (hind : P ⟂ᵢ[μ] E) {V : ℝ} (hE0 : ∀ r m, ∫ ω, (E ω r m : ℝ) ∂μ = 0)
    (hEE : ∀ r m r' m', (r, m) ≠ (r', m') → ∫ ω, (E ω r m : ℝ) * E ω r' m' ∂μ = 0)
    (hE2 : ∀ r m, ∫ ω, (E ω r m : ℝ) ^ 2 ∂μ ≤ V)
    (hEL : ∀ r m, MemLp (fun ω => (E ω r m : ℝ)) 2 μ)
    (d : α → Trlwe (ZMod (2 ^ q)) N) (y : α → ℝ) (hyL : MemLp (fun ω => y (P ω)) 2 μ)
    (hρρ : ∀ x x', x ≠ x' → ∫ ω, (trlweDigitRound word q B b l (d (P ω)) x : ℝ) *
      trlweDigitRound word q B b l (d (P ω)) x' ∂μ = 0)
    (hρy : ∀ x, ∫ ω, (trlweDigitRound word q B b l (d (P ω)) x : ℝ) * y (P ω) ∂μ = 0)
    (j : Fin N) :
    MemLp (fun ω => y (P ω) + (extProdNoise word q B l (d (P ω)) (E ω) j : ℝ) +
      μm * (extProdRound word q B b l s (d (P ω)) j : ℝ)) 2 μ ∧
    ∫ ω, (y (P ω) + (extProdNoise word q B l (d (P ω)) (E ω) j : ℝ) +
      μm * (extProdRound word q B b l s (d (P ω)) j : ℝ)) ^ 2 ∂μ ≤
      ∫ ω, y (P ω) ^ 2 ∂μ + (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) +
        (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) := by
  obtain ⟨hB, hb, hl, hq⟩ := id hG
  let Ef : Ω → Fin (2 * l) × Fin N → ℤ := fun ω b => E ω b.1 b.2
  have hEf : Measurable Ef := (measurable_of_countable
    (fun e : Fin (2 * l) → Fin N → ℤ => fun b : Fin (2 * l) × Fin N => e b.1 b.2)).comp hEm
  have hindF : P ⟂ᵢ[μ] Ef := hind.comp measurable_id (measurable_of_countable
    (fun e : Fin (2 * l) → Fin N → ℤ => fun b : Fin (2 * l) × Fin N => e b.1 b.2))
  let ρ : Ω → Fin N ⊕ Fin N → ℤ := fun ω => trlweDigitRound word q B b l (d (P ω))
  have hρm : Measurable ρ :=
    (measurable_of_countable (fun p => trlweDigitRound word q B b l (d p))).comp hP
  have hρε : ∀ ω x, |(ρ ω x : ℝ)| ≤ (2 : ℝ) ^ (q - b * l) / 2 := fun ω x =>
    abs_trlweDigitRound_le hB hb hl hq _ x
  let R : α → ℝ := fun p => (extProdRound word q B b l s (d p) j : ℝ)
  have hR : ∀ ω, R (P ω) = (ρ ω (.inr j) : ℝ) - ∑ m, (ncCol s j m : ℝ) * ρ ω (.inl m) :=
    fun ω => extProdRound_eq word q B b s _ j
  have hL : ∀ x, MemLp (fun ω => (ρ ω x : ℝ)) 2 μ := fun x => memLp_of_abs_le
    ((measurable_of_countable (fun e : Fin N ⊕ Fin N → ℤ => (e x : ℝ))).comp
      hρm).aestronglyMeasurable (hρε · x) 2
  have hRL : MemLp (fun ω => R (P ω)) 2 μ := by
    rw [show (fun ω => R (P ω)) = fun ω => (ρ ω (.inr j) : ℝ) -
      ∑ m, (ncCol s j m : ℝ) * ρ ω (.inl m) from funext hR]
    exact (hL _).sub (memLp_finsetSum _ fun m _ => (hL _).const_mul _)
  let y' : α → ℝ := fun p => y p + (μm : ℝ) * R p
  have hy'L : MemLp (fun ω => y' (P ω)) 2 μ := hyL.add (hRL.const_mul _)
  let c := fun p (a : (Fin l ⊕ Fin l) × Fin N) => (extProdCoef word q B l (d p) j a : ℝ)
  let π := fun a : (Fin l ⊕ Fin l) × Fin N => (gadgetRow a.1, a.2)
  have heq : ∀ ω, y (P ω) + (extProdNoise word q B l (d (P ω)) (E ω) j : ℝ) +
      μm * (extProdRound word q B b l s (d (P ω)) j : ℝ) =
        y' (P ω) + ∑ a, c (P ω) a * Ef ω (π a) := by
    intro ω
    simp only [y', R, c, Ef, π, extProdNoise_eq_sum]
    push_cast
    ring
  have hcb : ∀ p a, |c p a| ≤ ((B / 2 : ℕ) : ℝ) := fun p a => by
    have h := abs_extProdCoef_le hB hb hl hq (d p) j a
    change |((extProdCoef word q B l (d p) j a : ℤ) : ℝ)| ≤ _
    rw [← Int.cast_abs]
    have h' : ((|extProdCoef word q B l (d p) j a| : ℤ) : ℝ) ≤ (((B / 2 : ℕ) : ℤ) : ℝ) :=
      Int.cast_le.mpr h
    rwa [Int.cast_natCast] at h'
  have hcm : ∀ a, MemLp (fun ω => c (P ω) a) ⊤ μ := fun a =>
    memLp_top_of_bound ((measurable_of_countable (fun p => c p a)).comp hP).aestronglyMeasurable
      _ (Filter.Eventually.of_forall fun ω => by simpa [Real.norm_eq_abs] using hcb (P ω) a)
  simp only [heq]
  refine ⟨hy'L.add (memLp_finsetSum _ fun a _ => (hcm a).mul (hEL (π a).1 (π a).2)), ?_⟩
  have hcore := integral_sq_add_noise_le (μ := μ) hP hEf hindF (V := V)
    (D := ((B / 2 : ℕ) : ℝ)) (fun b => hE0 b.1 b.2)
    (fun b b' hbb => hEE b.1 b.2 b'.1 b'.2 hbb) (fun b => hE2 b.1 b.2)
    (fun b => hEL b.1 b.2) π gadgetRow_pair_injective y' hy'L c hcb
  have hy2 : ∫ ω, y' (P ω) ^ 2 ∂μ ≤
      ∫ ω, y (P ω) ^ 2 ∂μ + (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2 := by
    change ∫ ω, (y (P ω) + (μm : ℝ) * R (P ω)) ^ 2 ∂μ ≤ _
    rw [integral_sq_add_of_integral_mul_eq_zero hyL (hRL.const_mul _)]
    · rw [show (fun ω => ((μm : ℝ) * R (P ω)) ^ 2) = fun ω => (μm : ℝ) ^ 2 * R (P ω) ^ 2 from
        funext fun ω => by ring, integral_const_mul]
      have hR2 : ∫ ω, R (P ω) ^ 2 ∂μ ≤ (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2 := by
        rw [show (fun ω => R (P ω) ^ 2) = fun ω => ((ρ ω (.inr j) : ℝ) -
          ∑ m, (ncCol s j m : ℝ) * ρ ω (.inl m)) ^ 2 from funext fun ω => by rw [hR]]
        exact integral_sq_round_le hρm hρε hρρ s hs j
      have hμ2 : (μm : ℝ) ^ 2 ≤ 1 := by
        have : (μm : ℝ) ≤ 1 := by exact_mod_cast hμ
        nlinarith [Nat.cast_nonneg (α := ℝ) μm]
      have hR0 : 0 ≤ ∫ ω, R (P ω) ^ 2 ∂μ := integral_nonneg fun ω => by positivity
      have := mul_le_of_le_one_left hR0 hμ2
      linarith
    · rw [show (fun ω => y (P ω) * ((μm : ℝ) * R (P ω))) = fun ω => (μm : ℝ) *
        (y (P ω) * ((ρ ω (.inr j) : ℝ) - ∑ m, (ncCol s j m : ℝ) * ρ ω (.inl m))) from
          funext fun ω => by rw [hR]; ring, integral_const_mul,
        integral_mul_round_eq_zero hρm hρε hyL hρy s j, mul_zero]
  have hcard : (Fintype.card ((Fin l ⊕ Fin l) × Fin N) : ℝ) = 2 * l * N := by
    push_cast [Fintype.card_prod, Fintype.card_sum, Fintype.card_fin]; ring
  rw [hcard] at hcore
  linarith [hcore, hy2]

/-- The CMux's error, `cand0`'s error `e0` if `μm = 0` and `cand1`'s `e1` if
`μm = 1`, plus the external product's new error on `cand1 - cand0`: square
integrable, second moment at most `max v0 v1` plus
`2 * l * N * (B / 2)^2 * V + (1 + N) * ε^2`. -/
theorem cmuxErr_memLp_and_sq_le {word q B b μm : ℕ} (hG : GadgetParams word q B b l)
    (hμ : μm ≤ 1) (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1)
    (d0 d1 : Ω → Trlwe (ZMod (2 ^ q)) N) (e0 e1 : Ω → Fin N → ℤ)
    (hdm : Measurable fun ω => (d0 ω, d1 ω, e0 ω, e1 ω))
    {E : Ω → Fin (2 * l) → Fin N → ℤ} (hEm : Measurable E)
    (hind : (fun ω => (d0 ω, d1 ω, e0 ω, e1 ω)) ⟂ᵢ[μ] E) {V : ℝ}
    (hE0 : ∀ r m, ∫ ω, (E ω r m : ℝ) ∂μ = 0)
    (hEE : ∀ r m r' m', (r, m) ≠ (r', m') → ∫ ω, (E ω r m : ℝ) * E ω r' m' ∂μ = 0)
    (hE2 : ∀ r m, ∫ ω, (E ω r m : ℝ) ^ 2 ∂μ ≤ V)
    (hEL : ∀ r m, MemLp (fun ω => (E ω r m : ℝ)) 2 μ) {v0 v1 : ℝ}
    (he0L : ∀ j, MemLp (fun ω => (e0 ω j : ℝ)) 2 μ)
    (he1L : ∀ j, MemLp (fun ω => (e1 ω j : ℝ)) 2 μ)
    (he0 : ∀ j, ∫ ω, (e0 ω j : ℝ) ^ 2 ∂μ ≤ v0) (he1 : ∀ j, ∫ ω, (e1 ω j : ℝ) ^ 2 ∂μ ≤ v1)
    (hρρ : ∀ x x', x ≠ x' → ∫ ω, (trlweDigitRound word q B b l (trlweSub (d1 ω) (d0 ω)) x : ℝ) *
      trlweDigitRound word q B b l (trlweSub (d1 ω) (d0 ω)) x' ∂μ = 0)
    (hρe : ∀ x j, ∫ ω, (trlweDigitRound word q B b l (trlweSub (d1 ω) (d0 ω)) x : ℝ) *
      ((if μm = 0 then e0 ω j else e1 ω j : ℤ) : ℝ) ∂μ = 0)
    (j : Fin N) :
    MemLp (fun ω => (((if μm = 0 then e0 ω j else e1 ω j) +
      extProdNoise word q B l (trlweSub (d1 ω) (d0 ω)) (E ω) j +
        μm * extProdRound word q B b l s (trlweSub (d1 ω) (d0 ω)) j : ℤ) : ℝ)) 2 μ ∧
    ∫ ω, (((if μm = 0 then e0 ω j else e1 ω j) +
      extProdNoise word q B l (trlweSub (d1 ω) (d0 ω)) (E ω) j +
        μm * extProdRound word q B b l s (trlweSub (d1 ω) (d0 ω)) j : ℤ) : ℝ) ^ 2 ∂μ ≤
      max v0 v1 + (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) +
        (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) := by
  let y : Trlwe (ZMod (2 ^ q)) N × Trlwe (ZMod (2 ^ q)) N × (Fin N → ℤ) × (Fin N → ℤ) → ℝ :=
    fun p => ((if μm = 0 then p.2.2.1 j else p.2.2.2 j : ℤ) : ℝ)
  have hyL : MemLp (fun ω => y (d0 ω, d1 ω, e0 ω, e1 ω)) 2 μ := by
    by_cases h : μm = 0
    · simpa [y, h] using he0L j
    · simpa [y, h] using he1L j
  have hy2 : ∫ ω, y (d0 ω, d1 ω, e0 ω, e1 ω) ^ 2 ∂μ ≤ max v0 v1 := by
    by_cases h : μm = 0
    · simpa [y, h] using (he0 j).trans (le_max_left _ _)
    · simpa [y, h] using (he1 j).trans (le_max_right _ _)
  obtain ⟨hL, hle⟩ := extProdErr_memLp_and_sq_le hG hμ s hs hdm hEm hind hE0 hEE hE2 hEL
    (fun p => trlweSub p.2.1 p.1) y hyL hρρ (fun x => hρe x j) j
  have e : ∀ ω, ((((if μm = 0 then e0 ω j else e1 ω j) +
      extProdNoise word q B l (trlweSub (d1 ω) (d0 ω)) (E ω) j +
        μm * extProdRound word q B b l s (trlweSub (d1 ω) (d0 ω)) j : ℤ) : ℝ)) =
      y (d0 ω, d1 ω, e0 ω, e1 ω) +
        (extProdNoise word q B l (trlweSub (d1 ω) (d0 ω)) (E ω) j : ℝ) +
          μm * (extProdRound word q B b l s (trlweSub (d1 ω) (d0 ω)) j : ℝ) := by
    intro ω; simp only [y]; push_cast; ring
  simp only [e]
  exact ⟨hL, by linarith⟩

theorem blindRotateErr_memLp_and_sq_le [NeZero N] {n word q B b : ℕ}
    (hG : GadgetParams word q B b l) (P : PolyMul (ZMod (2 ^ q)) N)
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
    have hbkOf : ∀ ω (i : Fin n), (i : ℕ) < k → bkOf (Pk ω) i = bk ω i := by
      intro ω i hi; simp [bkOf, Pk, roundsBefore, hi]
    have hEOf : ∀ ω (i : Fin n), (i : ℕ) < k → EOf (Pk ω) i = E ω i := by
      intro ω i hi; simp [EOf, Pk, roundsBefore, hi]
    -- round `k` is the CMux of `acc` and `rotate(acc, a)` under `bk k`
    let a := amount ⟨k, by omega⟩
    let d0 : Ω → Trlwe (ZMod (2 ^ q)) N := fun ω => blindRotateAcc q P word B l tv amount (bk ω) k
    let d1 : Ω → Trlwe (ZMod (2 ^ q)) N := fun ω => trlweRotate (d0 ω) a
    let e0 : Ω → Fin N → ℤ := fun ω => blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) k
    let e1 : Ω → Fin N → ℤ := fun ω => rotate (e0 ω) a
    let g := fun p => (blindRotateAcc q P word B l tv amount (bkOf p) k,
      trlweRotate (blindRotateAcc q P word B l tv amount (bkOf p) k) a,
      blindRotateErr q P word B b l s tv amount z (bkOf p) (EOf p) k,
      rotate (blindRotateErr q P word B b l s tv amount z (bkOf p) (EOf p) k) a)
    have hg : (fun ω => (d0 ω, d1 ω, e0 ω, e1 ω)) = g ∘ Pk := by
      funext ω
      have hacc := blindRotateAcc_congr q P word B tv amount k (hbkOf ω)
      have herr := blindRotateErr_congr q P word B b s tv amount z k
        (fun i hi => ⟨hbkOf ω i hi, hEOf ω i hi⟩)
      simp only [Function.comp, g, d0, d1, e0, e1, hacc, herr]
    have hdm : Measurable fun ω => (d0 ω, d1 ω, e0 ω, e1 ω) := by
      rw [hg]; exact (measurable_of_countable g).comp hP
    have hindC : (fun ω => (d0 ω, d1 ω, e0 ω, e1 ω)) ⟂ᵢ[μ] fun ω => E ω kk := by
      rw [hg]; exact (hind kk).comp (measurable_of_countable g) measurable_id
    have he1 : ∀ j, MemLp (fun ω => (e1 ω j : ℝ)) 2 μ ∧ ∫ ω, (e1 ω j : ℝ) ^ 2 ∂μ ≤
        k * (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) +
          (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) := by
      intro j
      obtain ⟨i', σ, hσ, hrot⟩ := rotate_eq_sign (N := N) a j
      obtain ⟨hL', hI'⟩ := ih (by omega) i'
      have e : (fun ω => (e1 ω j : ℝ)) = fun ω => (σ : ℝ) * (e0 ω i' : ℝ) :=
        funext fun ω => by simp only [e1, hrot]; push_cast; ring
      have hσ' : (σ : ℝ) ^ 2 = 1 := by exact_mod_cast hσ
      refine ⟨by rw [e]; exact hL'.const_mul _, ?_⟩
      rw [show (fun ω => (e1 ω j : ℝ) ^ 2) = fun ω => (e0 ω i' : ℝ) ^ 2 from
        funext fun ω => by rw [congrFun e ω, mul_pow, hσ', one_mul]]
      exact hI'
    have hsel : ∀ ω j, (if z kk = 0 then e0 ω j else e1 ω j) = rotate (e0 ω) (a * z kk) j := by
      intro ω j
      rcases Nat.le_one_iff_eq_zero_or_eq_one.mp (hz kk) with h | h
      · simp [h, rotate_zero_eq]
      · simp [h, e1]
    have hρeC : ∀ x j, ∫ ω, (trlweDigitRound word q B b l (trlweSub (d1 ω) (d0 ω)) x : ℝ) *
        ((if z kk = 0 then e0 ω j else e1 ω j : ℤ) : ℝ) ∂μ = 0 := by
      intro x j
      obtain ⟨i', σ, -, hrot⟩ := rotate_eq_sign (N := N) (a * z kk) j
      have h0 : ∫ ω, (trlweDigitRound word q B b l (trlweSub (d1 ω) (d0 ω)) x : ℝ) *
          (e0 ω i' : ℝ) ∂μ = 0 := hρe kk x i'
      simp only [hsel, hrot]
      rw [show (fun ω => (trlweDigitRound word q B b l (trlweSub (d1 ω) (d0 ω)) x : ℝ) *
        ((σ * e0 ω i' : ℤ) : ℝ)) = fun ω => (σ : ℝ) *
          ((trlweDigitRound word q B b l (trlweSub (d1 ω) (d0 ω)) x : ℝ) * (e0 ω i' : ℝ)) from
            funext fun ω => by push_cast; ring, integral_const_mul, h0, mul_zero]
    have hEk : Measurable fun ω => E ω kk := (measurable_pi_apply kk).comp hEm
    obtain ⟨hL, hle⟩ := cmuxErr_memLp_and_sq_le (μ := μ) hG (hz kk) s hs d0 d1 e0 e1 hdm
      hEk hindC (fun r m => hE0 kk r m) (fun r m r' m' h => hEE kk r m r' m' h)
      (fun r m => hE2 kk r m) (fun r m => hEL kk r m) (fun j => (ih (by omega) j).1)
      (fun j => (he1 j).1) (fun j => (ih (by omega) j).2) (fun j => (he1 j).2) (hρρ kk) hρeC j
    have hstep : ∀ ω, blindRotateErr q P word B b l s tv amount z (bk ω) (E ω) (k + 1) j =
        (if z kk = 0 then e0 ω j else e1 ω j) +
          extProdNoise word q B l (trlweSub (d1 ω) (d0 ω)) (E ω kk) j +
            z kk * extProdRound word q B b l s (trlweSub (d1 ω) (d0 ω)) j := by
      intro ω
      rw [hsel ω j]
      simp only [blindRotateErr, dite_eq_left hkn]
      rfl
    simp only [hstep]
    rw [max_self] at hle
    refine ⟨hL, ?_⟩
    rw [Nat.cast_succ]
    linarith

end BlindRotateMain

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: steps of `Variance/Soundness.lean`

The results of `Variance/Soundness.lean` are proved from these, in units of
`2^-q`. A review reads those instead; Lean checks these.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

section Results

variable {N l : ℕ} [IsProbabilityMeasure μ]

omit [IsProbabilityMeasure μ] in
/-- `Add`'s error: with the inputs' errors `e1` and `e2` of second moment at most
`v1` and `v2` at each coefficient and uncorrelated, the sum's error
(`trlwePhase_add`) has second moment at most `v1 + v2`:
`VarianceNoisePolicy<Add>`. -/
theorem integral_trlweAddErr_sq_le (e1 e2 : Ω → Fin N → ℤ)
    (he1L : ∀ j, MemLp (fun ω => (e1 ω j : ℝ)) 2 μ) (he2L : ∀ j, MemLp (fun ω => (e2 ω j : ℝ)) 2 μ)
    {v1 v2 : ℝ} (hv1 : ∀ j, ∫ ω, (e1 ω j : ℝ) ^ 2 ∂μ ≤ v1)
    (hv2 : ∀ j, ∫ ω, (e2 ω j : ℝ) ^ 2 ∂μ ≤ v2)
    (he12 : ∀ j, ∫ ω, (e1 ω j : ℝ) * e2 ω j ∂μ = 0) (j : Fin N) :
    ∫ ω, ((e1 ω j + e2 ω j : ℤ) : ℝ) ^ 2 ∂μ ≤ v1 + v2 := by
  push_cast
  rw [integral_sq_add_of_integral_mul_eq_zero (he1L j) (he2L j) (he12 j)]
  linarith [hv1 j, hv2 j]

omit [IsProbabilityMeasure μ] in
/-- `Sub`'s error, as `integral_trlweAddErr_sq_le` (`trlwePhase_sub`):
`VarianceNoisePolicy<Sub>`. -/
theorem integral_trlweSubErr_sq_le (e1 e2 : Ω → Fin N → ℤ)
    (he1L : ∀ j, MemLp (fun ω => (e1 ω j : ℝ)) 2 μ) (he2L : ∀ j, MemLp (fun ω => (e2 ω j : ℝ)) 2 μ)
    {v1 v2 : ℝ} (hv1 : ∀ j, ∫ ω, (e1 ω j : ℝ) ^ 2 ∂μ ≤ v1)
    (hv2 : ∀ j, ∫ ω, (e2 ω j : ℝ) ^ 2 ∂μ ≤ v2)
    (he12 : ∀ j, ∫ ω, (e1 ω j : ℝ) * e2 ω j ∂μ = 0) (j : Fin N) :
    ∫ ω, ((e1 ω j - e2 ω j : ℤ) : ℝ) ^ 2 ∂μ ≤ v1 + v2 := by
  have h := integral_sq_add_of_integral_mul_eq_zero (Y := fun ω => -(e2 ω j : ℝ)) (he1L j)
    ((he2L j).neg : MemLp (fun ω => -(e2 ω j : ℝ)) 2 μ)
    (by rw [show (fun ω => (e1 ω j : ℝ) * -(e2 ω j : ℝ)) = fun ω => -((e1 ω j : ℝ) * e2 ω j)
      from funext fun ω => by ring, integral_neg, he12 j, neg_zero])
  rw [show (fun ω => ((e1 ω j - e2 ω j : ℤ) : ℝ) ^ 2) =
    fun ω => ((e1 ω j : ℝ) + -(e2 ω j : ℝ)) ^ 2 from funext fun ω => by push_cast; ring, h]
  simp only [neg_sq]
  linarith [hv1 j, hv2 j]

/-- The external product adds at most `vartheta` to the error so far: with the
TRGSW's rows' noise `E` random and

* `P`: what the decomposed TRLWE `d` and an error `y` so far are determined by,
  `E` independent of `P`,
* `hE0`, `hEE`, `hE2`: `E`'s coefficients mean `0`, pairwise uncorrelated, of
  second moment at most `V`,
* `hρρ`, `hρy` (the Independence Heuristic): the rounding errors of `d`'s
  decomposition pairwise uncorrelated and uncorrelated with `y`,

`y` plus the external product's new error on `d` for a TRGSW of `μm ≤ 1`
(`trlwePhase_externalProduct_err`), `extProdNoise + μm * extProdRound`, has
second moment at most `E[y^2]` plus
`vartheta = 2 * l * N * (B / 2)^2 * V + (1 + N) * ε^2`, `ε = 2^(q - b * l) / 2`:
`cmux_vartheta`. -/
theorem integral_extProdErr_sq_le {α : Type*} [MeasurableSpace α] [Countable α]
    [MeasurableSingletonClass α] {word q B b μm : ℕ} (hG : GadgetParams word q B b l)
    (hμ : μm ≤ 1) (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1)
    {P : Ω → α} (hP : Measurable P) {E : Ω → Fin (2 * l) → Fin N → ℤ} (hEm : Measurable E)
    (hind : P ⟂ᵢ[μ] E) {V : ℝ} (hE0 : ∀ r m, ∫ ω, (E ω r m : ℝ) ∂μ = 0)
    (hEE : ∀ r m r' m', (r, m) ≠ (r', m') → ∫ ω, (E ω r m : ℝ) * E ω r' m' ∂μ = 0)
    (hE2 : ∀ r m, ∫ ω, (E ω r m : ℝ) ^ 2 ∂μ ≤ V)
    (hEL : ∀ r m, MemLp (fun ω => (E ω r m : ℝ)) 2 μ)
    (d : α → Trlwe (ZMod (2 ^ q)) N) (y : α → ℝ) (hyL : MemLp (fun ω => y (P ω)) 2 μ)
    (hρρ : ∀ x x', x ≠ x' → ∫ ω, (trlweDigitRound word q B b l (d (P ω)) x : ℝ) *
      trlweDigitRound word q B b l (d (P ω)) x' ∂μ = 0)
    (hρy : ∀ x, ∫ ω, (trlweDigitRound word q B b l (d (P ω)) x : ℝ) * y (P ω) ∂μ = 0)
    (j : Fin N) :
    ∫ ω, (y (P ω) + (extProdNoise word q B l (d (P ω)) (E ω) j : ℝ) +
      μm * (extProdRound word q B b l s (d (P ω)) j : ℝ)) ^ 2 ∂μ ≤
      ∫ ω, y (P ω) ^ 2 ∂μ + (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) +
        (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) := by
  exact (extProdErr_memLp_and_sq_le hG hμ s hs hP hEm hind hE0 hEE hE2 hEL d y hyL hρρ hρy j).2

/-- `ExternalProduct`'s error: for an input TRLWE `c` of error `e`, the output's
error is `μm * e + extProdNoise + μm * extProdRound`
(`trlwePhase_externalProduct_err`). With `E` independent of `c` and `e`, the
hypotheses of `integral_extProdErr_sq_le` on `E` and on `c`'s rounding errors,
and `e`'s coefficients of second moment at most `v`, it has second moment at
most `v + vartheta`: `VarianceNoisePolicy<ExternalProduct>`. -/
theorem integral_externalProductErr_sq_le {word q B b μm : ℕ} (hG : GadgetParams word q B b l)
    (hμ : μm ≤ 1) (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1)
    (c : Ω → Trlwe (ZMod (2 ^ q)) N) (e : Ω → Fin N → ℤ) (hcm : Measurable fun ω => (c ω, e ω))
    {E : Ω → Fin (2 * l) → Fin N → ℤ} (hEm : Measurable E)
    (hind : (fun ω => (c ω, e ω)) ⟂ᵢ[μ] E) {V : ℝ}
    (hE0 : ∀ r m, ∫ ω, (E ω r m : ℝ) ∂μ = 0)
    (hEE : ∀ r m r' m', (r, m) ≠ (r', m') → ∫ ω, (E ω r m : ℝ) * E ω r' m' ∂μ = 0)
    (hE2 : ∀ r m, ∫ ω, (E ω r m : ℝ) ^ 2 ∂μ ≤ V)
    (hEL : ∀ r m, MemLp (fun ω => (E ω r m : ℝ)) 2 μ) {v : ℝ}
    (heL : ∀ j, MemLp (fun ω => (e ω j : ℝ)) 2 μ) (he : ∀ j, ∫ ω, (e ω j : ℝ) ^ 2 ∂μ ≤ v)
    (hρρ : ∀ x x', x ≠ x' → ∫ ω, (trlweDigitRound word q B b l (c ω) x : ℝ) *
      trlweDigitRound word q B b l (c ω) x' ∂μ = 0)
    (hρe : ∀ x j, ∫ ω, (trlweDigitRound word q B b l (c ω) x : ℝ) * e ω j ∂μ = 0)
    (j : Fin N) :
    ∫ ω, ((μm * e ω j + extProdNoise word q B l (c ω) (E ω) j +
      μm * extProdRound word q B b l s (c ω) j : ℤ) : ℝ) ^ 2 ∂μ ≤
      v + (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) +
        (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) := by
  let y : Trlwe (ZMod (2 ^ q)) N × (Fin N → ℤ) → ℝ := fun p => (μm : ℝ) * (p.2 j : ℝ)
  have hyL : MemLp (fun ω => y (c ω, e ω)) 2 μ := (heL j).const_mul _
  have hρy : ∀ x, ∫ ω, (trlweDigitRound word q B b l (c ω) x : ℝ) * y (c ω, e ω) ∂μ = 0 := by
    intro x
    rw [show (fun ω => (trlweDigitRound word q B b l (c ω) x : ℝ) * y (c ω, e ω)) =
      fun ω => (μm : ℝ) * ((trlweDigitRound word q B b l (c ω) x : ℝ) * e ω j) from
        funext fun ω => by simp only [y]; ring, integral_const_mul, hρe x j, mul_zero]
  have hle := integral_extProdErr_sq_le hG hμ s hs hcm hEm hind hE0 hEE hE2 hEL
    (fun p => p.1) y hyL hρρ hρy j
  have hy2 : ∫ ω, y (c ω, e ω) ^ 2 ∂μ ≤ v := by
    rw [show (fun ω => y (c ω, e ω) ^ 2) = fun ω => (μm : ℝ) ^ 2 * (e ω j : ℝ) ^ 2 from
      funext fun ω => by simp only [y]; ring, integral_const_mul]
    have hμ2 : (μm : ℝ) ^ 2 ≤ 1 := by
      have : (μm : ℝ) ≤ 1 := by exact_mod_cast hμ
      nlinarith [Nat.cast_nonneg (α := ℝ) μm]
    have h0 : 0 ≤ ∫ ω, (e ω j : ℝ) ^ 2 ∂μ := integral_nonneg fun ω => by positivity
    nlinarith [he j]
  rw [show (fun ω => ((μm * e ω j + extProdNoise word q B l (c ω) (E ω) j +
      μm * extProdRound word q B b l s (c ω) j : ℤ) : ℝ) ^ 2) = fun ω =>
        (y (c ω, e ω) + (extProdNoise word q B l (c ω) (E ω) j : ℝ) +
          μm * (extProdRound word q B b l s (c ω) j : ℝ)) ^ 2 from
    funext fun ω => by simp only [y]; push_cast; ring]
  linarith

/-- `CMux`'s error: for inputs `cand0` and `cand1` of errors `e0` and `e1`, the
output's error is `e0` if `μm = 0` and `e1` if `μm = 1`, plus the external
product's new error on `cand1 - cand0` (`trlwePhase_cmux_err`). With `E`
independent of the inputs and their errors, the hypotheses of
`integral_extProdErr_sq_le` on `E` and on the rounding errors of
`cand1 - cand0`, and the coefficients of `e0` and `e1` of second moment at most
`v0` and `v1`, it has second moment at most `max v0 v1 + vartheta`:
`VarianceNoisePolicy<CMux>`. -/
theorem integral_cmuxErr_sq_le {word q B b μm : ℕ} (hG : GadgetParams word q B b l)
    (hμ : μm ≤ 1) (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1)
    (cand0 cand1 : Ω → Trlwe (ZMod (2 ^ q)) N) (e0 e1 : Ω → Fin N → ℤ)
    (hdm : Measurable fun ω => (cand0 ω, cand1 ω, e0 ω, e1 ω))
    {E : Ω → Fin (2 * l) → Fin N → ℤ} (hEm : Measurable E)
    (hind : (fun ω => (cand0 ω, cand1 ω, e0 ω, e1 ω)) ⟂ᵢ[μ] E) {V : ℝ}
    (hE0 : ∀ r m, ∫ ω, (E ω r m : ℝ) ∂μ = 0)
    (hEE : ∀ r m r' m', (r, m) ≠ (r', m') → ∫ ω, (E ω r m : ℝ) * E ω r' m' ∂μ = 0)
    (hE2 : ∀ r m, ∫ ω, (E ω r m : ℝ) ^ 2 ∂μ ≤ V)
    (hEL : ∀ r m, MemLp (fun ω => (E ω r m : ℝ)) 2 μ) {v0 v1 : ℝ}
    (he0L : ∀ j, MemLp (fun ω => (e0 ω j : ℝ)) 2 μ)
    (he1L : ∀ j, MemLp (fun ω => (e1 ω j : ℝ)) 2 μ)
    (he0 : ∀ j, ∫ ω, (e0 ω j : ℝ) ^ 2 ∂μ ≤ v0) (he1 : ∀ j, ∫ ω, (e1 ω j : ℝ) ^ 2 ∂μ ≤ v1)
    (hρρ : ∀ x x', x ≠ x' →
      ∫ ω, (trlweDigitRound word q B b l (trlweSub (cand1 ω) (cand0 ω)) x : ℝ) *
        trlweDigitRound word q B b l (trlweSub (cand1 ω) (cand0 ω)) x' ∂μ = 0)
    (hρe : ∀ x j, ∫ ω, (trlweDigitRound word q B b l (trlweSub (cand1 ω) (cand0 ω)) x : ℝ) *
      ((if μm = 0 then e0 ω j else e1 ω j : ℤ) : ℝ) ∂μ = 0)
    (j : Fin N) :
    ∫ ω, (((if μm = 0 then e0 ω j else e1 ω j) +
      extProdNoise word q B l (trlweSub (cand1 ω) (cand0 ω)) (E ω) j +
        μm * extProdRound word q B b l s (trlweSub (cand1 ω) (cand0 ω)) j : ℤ) : ℝ) ^ 2 ∂μ ≤
      max v0 v1 + (2 * l * N * (((B / 2 : ℕ) : ℝ) ^ 2 * V) +
        (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) := by
  exact (cmuxErr_memLp_and_sq_le hG hμ s hs cand0 cand1 e0 e1 hdm hEm hind hE0 hEE hE2 hEL he0L
      he1L he0 he1 hρρ hρe j).2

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
`VarianceNoisePolicy<BlindRotate>`'s `n * cmux_vartheta`. Each round is a CMux
of `acc` and `rotate(acc, a_k)` under `bk k`; the proof applies the lemma behind
`integral_cmuxErr_sq_le` round by round. -/
theorem integral_blindRotateErr_sq_le [NeZero N] {n word q B b : ℕ}
    (hG : GadgetParams word q B b l) (P : PolyMul (ZMod (2 ^ q)) N)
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
        (1 + N) * ((2 : ℝ) ^ (q - b * l) / 2) ^ 2) := by
  exact (blindRotateErr_memLp_and_sq_le hG P s hs tv amount z hz bk E hbk hEm hind hE0 hEE hE2
      hEL hρρ hρe n le_rfl j).2

end Results

end Torqus
