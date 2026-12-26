/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.ExternalProduct

/-!
# The external product's error bound

With a TRGSW of `μ` whose rows' noise is at most `β` in each coefficient and a
secret with coefficients in `[-1, 1]`, the phase of the external product is
`μ` times the TRLWE's phase plus an error of at most
`2 * l * N * (B / 2) * β + μ * (1 + N) * ε` in each coefficient, with
`ε = 2^(q - b * l) / 2`, the decomposition's rounding error. On the torus,
dividing by `2^q`, this is `2 l N (B / 2) β' + μ (1 + N) / (2 B^l)` with `β'`
the rows' noise on the torus.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {N l : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: the error, written out

The external product's error is `extProdNoise + μ * extProdRound`. These are
not C++ code: they name the two parts of the error, so that the variance
analysis can treat them separately.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- The rows' noise `E` weighted by the digits of `trlwe`: coefficient `k` of
`∑ i, Da_i * E_i + Db_i * E_(l + i)`, `Da_i` and `Db_i` digit polynomial `i`
of `trlwe.a()` and `trlwe.b()`. -/
def extProdNoise (word q B l : ℕ) (c : Trlwe (ZMod (2 ^ q)) N)
    (E : Fin (2 * l) → Fin N → ℤ) : Fin N → ℤ := fun k =>
  ∑ i : Fin l, (negacyclicMul (gadgetRepr word q B l c.a i) (E (Trgsw.rowA i)) k +
    negacyclicMul (gadgetRepr word q B l c.b i) (E (Trgsw.rowB i)) k)

/-- The decomposition's rounding error under the secret `s`: coefficient `k`
of `ε_b - s * ε_a`, `ε_a` and `ε_b` the `gadgetDigitRound` of each coefficient of
`trlwe.a()` and `trlwe.b()`. -/
def extProdRound (word q B b l : ℕ) (s : Fin N → ℤ) (c : Trlwe (ZMod (2 ^ q)) N) :
    Fin N → ℤ := fun k =>
  gadgetDigitRound word q B b l (c.b k).val -
    negacyclicMul s (fun j => gadgetDigitRound word q B b l (c.a j).val) k

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

private theorem negacyclicMul_cast {R : Type*} [CommRing R] (a b : Fin N → ℤ) :
    negacyclicMul (fun j => (a j : R)) (fun j => (b j : R)) =
      fun k => ((negacyclicMul a b k : ℤ) : R) := by
  funext k
  simp only [negacyclicMul, Int.cast_sum]
  refine Finset.sum_congr rfl fun i _ => Finset.sum_congr rfl fun j _ => ?_
  split_ifs <;> push_cast <;> rfl

private theorem mk_toPoly_mul_cast {R : Type*} [CommRing R] (a b : Fin N → ℤ) :
    Ideal.Quotient.mk (negacyclicIdeal R N)
        (toPoly (fun j => (a j : R)) * toPoly (fun j => (b j : R))) =
      Ideal.Quotient.mk (negacyclicIdeal R N)
        (toPoly (fun k => ((negacyclicMul a b k : ℤ) : R))) := by
  rw [← negacyclicMul_spec, negacyclicMul_cast]

/-- A coefficient of the negacyclic product of `a` and `b`, with coefficients
at most `x` and `y`, is at most `N * x * y`: for each `i`, at most one `j`
lands on it. -/
private theorem abs_negacyclicMul_le (a b : Fin N → ℤ) {x y : ℤ} (hy : 0 ≤ y)
    (ha : ∀ i, |a i| ≤ x) (hb : ∀ j, |b j| ≤ y) (k : Fin N) :
    |negacyclicMul a b k| ≤ N * x * y := by
  have hx : ∀ i : Fin N, 0 ≤ x := fun i => (abs_nonneg _).trans (ha i)
  have hrow : ∀ i : Fin N, |∑ j : Fin N,
      (if (i : ℕ) + j = k then a i * b j
        else if (i : ℕ) + j = k + N then -(a i * b j) else 0)| ≤ x * y := by
    intro i
    set S := Finset.univ.filter (fun j : Fin N => (i : ℕ) + j = k ∨ (i : ℕ) + j = k + N)
    have hcard : S.card ≤ 1 := by
      rw [Finset.card_le_one]
      intro j₁ h₁ j₂ h₂
      simp only [S, Finset.mem_filter, Finset.mem_univ, true_and] at h₁ h₂
      ext
      have := j₁.isLt; have := j₂.isLt; have := k.isLt; omega
    calc _ ≤ ∑ j : Fin N, |(if (i : ℕ) + j = k then a i * b j
            else if (i : ℕ) + j = k + N then -(a i * b j) else 0)| :=
          Finset.abs_sum_le_sum_abs _ _
      _ ≤ ∑ j : Fin N, (if (i : ℕ) + j = k ∨ (i : ℕ) + j = k + N then x * y else 0) := by
          refine Finset.sum_le_sum fun j _ => ?_
          have hab : |a i * b j| ≤ x * y := by
            rw [abs_mul]; exact mul_le_mul (ha i) (hb j) (abs_nonneg _) (hx i)
          split_ifs <;> simp_all [abs_neg]
      _ = S.card * (x * y) := by rw [Finset.sum_ite, Finset.sum_const_zero, add_zero,
            Finset.sum_const, nsmul_eq_mul]
      _ ≤ 1 * (x * y) := by
          exact mul_le_mul_of_nonneg_right (by exact_mod_cast hcard)
            (mul_nonneg (hx i) hy)
      _ = x * y := one_mul _
  calc |negacyclicMul a b k| ≤ ∑ i : Fin N, |∑ j : Fin N,
        (if (i : ℕ) + j = k then a i * b j
          else if (i : ℕ) + j = k + N then -(a i * b j) else 0)| :=
        Finset.abs_sum_le_sum_abs _ _
    _ ≤ ∑ _i : Fin N, x * y := Finset.sum_le_sum fun i _ => hrow i
    _ = N * x * y := by simp [mul_assoc]

private theorem toPoly_sum' {ι : Type*} {R : Type*} [CommRing R] (s : Finset ι)
    (f : ι → Fin N → R) : toPoly (fun j => ∑ i ∈ s, f i j) = ∑ i ∈ s, toPoly (f i) := by
  simp only [toPoly, map_sum, Finset.sum_mul]
  exact Finset.sum_comm

private theorem toPoly_smul' {R : Type*} [CommRing R] (x : R) (f : Fin N → R) :
    toPoly (fun j => x * f j) = C x * toPoly f := by
  simp only [toPoly, map_mul, Finset.mul_sum, mul_assoc]

private theorem toPoly_sub' {R : Type*} [CommRing R] (a b : Fin N → R) :
    toPoly (fun i => a i - b i) = toPoly a - toPoly b := by
  simp only [toPoly, map_sub, sub_mul, Finset.sum_sub_distrib]

private theorem toPoly_smul'' {R : Type*} [CommRing R] (x : R) (f : Fin N → R) :
    toPoly (x • f) = C x * toPoly f :=
  toPoly_smul' x f

private theorem toPoly_sub'' {R : Type*} [CommRing R] (a b : Fin N → R) :
    toPoly (a - b) = toPoly a - toPoly b :=
  toPoly_sub' a b

private theorem toPoly_finsetSum {ι : Type*} {R : Type*} [CommRing R] (s : Finset ι)
    (f : ι → Fin N → R) : toPoly (∑ i ∈ s, f i) = ∑ i ∈ s, toPoly (f i) := by
  rw [← toPoly_sum']
  congr 1
  funext j
  simp [Finset.sum_apply]

private theorem abs_le_two_pow_div_two {e : ℤ} {r : ℕ} (h : 2 * |e| ≤ 2 ^ r) :
    |e| ≤ ((2 ^ r / 2 : ℕ) : ℤ) := by
  push_cast
  rw [Int.le_ediv_iff_mul_le (by norm_num)]
  linarith

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- With a TRGSW of `μ` as in `trlwePhase_externalProduct_trgsw`, its rows'
noise `E` an integer, the phase of the external product is `μ` times the
TRLWE's phase plus `extProdNoise + μ * extProdRound`. -/
theorem trlwePhase_externalProduct_err {word q B b μ : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b)
    (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
    (hP : P.Sums (2 * l) (B / 2)) (s : Fin N → ℤ)
    (trgsw : Trgsw (ZMod (2 ^ q)) N l) (c : Trlwe (ZMod (2 ^ q)) N)
    (E : Fin (2 * l) → Fin N → ℤ)
    (hA : ∀ i : Fin l, trlwePhase (fun j => (s j : ZMod (2 ^ q))) (trgsw (Trgsw.rowA i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j => (E (Trgsw.rowA i) j : ZMod (2 ^ q))) -
          C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)) *
            toPoly (fun j => (s j : ZMod (2 ^ q)))))
    (hR : ∀ i : Fin l, trlwePhase (fun j => (s j : ZMod (2 ^ q))) (trgsw (Trgsw.rowB i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j => (E (Trgsw.rowB i) j : ZMod (2 ^ q))) +
          C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)))) :
    trlwePhase (fun j => (s j : ZMod (2 ^ q))) (externalProduct q P word B l trgsw c) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N) (C (μ : ZMod (2 ^ q))) *
          trlwePhase (fun j => (s j : ZMod (2 ^ q))) c +
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (toPoly (fun j => ((extProdNoise word q B l c E j +
            μ * extProdRound word q B b l s c j : ℤ) : ZMod (2 ^ q)))) := by
  have heq := trlwePhase_externalProduct_trgsw_eq hB hb hl hq P hP
    (fun j => (s j : ZMod (2 ^ q))) trgsw c (fun r j => (E r j : ZMod (2 ^ q))) hA hR
  set εa : Fin N → ℤ := fun j => gadgetDigitRound word q B b l (c.a j).val
  set εb : Fin N → ℤ := fun j => gadgetDigitRound word q B b l (c.b j).val
  set dA : Fin l → Fin N → ℤ := fun i => gadgetRepr word q B l c.a i
  set dB : Fin l → Fin N → ℤ := fun i => gadgetRepr word q B l c.b i
  rw [heq, add_assoc]
  congr 1
  set castZ : (Fin N → ℤ) → Fin N → ZMod (2 ^ q) := fun v j => (v j : ZMod (2 ^ q))
  have hcast :
      castZ (fun j => extProdNoise word q B l c E j + μ * extProdRound word q B b l s c j) =
      ∑ i : Fin l, (castZ (negacyclicMul (dA i) (E (Trgsw.rowA i))) +
        castZ (negacyclicMul (dB i) (E (Trgsw.rowB i)))) +
      (μ : ZMod (2 ^ q)) • (castZ εb - castZ (negacyclicMul s εa)) := by
    funext k
    simp only [castZ, extProdNoise, extProdRound, Finset.sum_apply, Pi.add_apply, Pi.smul_apply,
      Pi.sub_apply, smul_eq_mul]
    push_cast
    rfl
  have hmul : ∀ a b : Fin N → ℤ, Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
      (toPoly (castZ (negacyclicMul a b))) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (castZ a) * toPoly (castZ b)) :=
    fun a b => (mk_toPoly_mul_cast a b).symm
  change _ = Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N) (toPoly (castZ _))
  rw [hcast]
  simp only [toPoly_add, toPoly_smul'', toPoly_sub'', toPoly_finsetSum, map_add, map_sum,
    map_mul, map_sub, hmul]
  rfl

/-- With the rows' noise at most `β`, `|extProdNoise j| ≤ 2 * l * N * (B / 2) * β`. -/
theorem abs_extProdNoise_le {word q B b β : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q)
    (hq : q ≤ word) (c : Trlwe (ZMod (2 ^ q)) N) (E : Fin (2 * l) → Fin N → ℤ)
    (hE : ∀ r j, |E r j| ≤ β) (k : Fin N) :
    |extProdNoise word q B l c E k| ≤ 2 * l * N * ((B / 2 : ℕ) : ℤ) * β := by
  have hd : ∀ (p : Fin N → ZMod (2 ^ q)) (i : Fin l) (j : Fin N),
      |gadgetRepr word q B l p i j| ≤ ((B / 2 : ℕ) : ℤ) :=
    fun p i j => gadgetDigit_abs_le hB hb hl hq _ _
  have hβ : (0 : ℤ) ≤ β := Nat.cast_nonneg β
  calc _ ≤ ∑ i : Fin l, |negacyclicMul (gadgetRepr word q B l c.a i) (E (Trgsw.rowA i)) k +
          negacyclicMul (gadgetRepr word q B l c.b i) (E (Trgsw.rowB i)) k| :=
        Finset.abs_sum_le_sum_abs _ _
    _ ≤ ∑ _i : Fin l, 2 * (N * ((B / 2 : ℕ) : ℤ) * β) := by
        refine Finset.sum_le_sum fun i _ => ?_
        have ha := abs_negacyclicMul_le (gadgetRepr word q B l c.a i) (E (Trgsw.rowA i)) hβ
          (hd c.a i) (hE _) k
        have hb' := abs_negacyclicMul_le (gadgetRepr word q B l c.b i) (E (Trgsw.rowB i)) hβ
          (hd c.b i) (hE _) k
        linarith [abs_add_le (negacyclicMul (gadgetRepr word q B l c.a i) (E (Trgsw.rowA i)) k)
          (negacyclicMul (gadgetRepr word q B l c.b i) (E (Trgsw.rowB i)) k)]
    _ = 2 * l * N * ((B / 2 : ℕ) : ℤ) * β := by
        rw [Finset.sum_const, Finset.card_univ, Fintype.card_fin, nsmul_eq_mul]; ring

/-- With a secret `s` with coefficients in `[-1, 1]`,
`|extProdRound j| ≤ (1 + N) * (2^(q - b * l) / 2)`. -/
theorem abs_extProdRound_le {word q B b : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q)
    (hq : q ≤ word) (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1) (c : Trlwe (ZMod (2 ^ q)) N)
    (k : Fin N) :
    |extProdRound word q B b l s c k| ≤ (1 + N) * ((2 ^ (q - b * l) / 2 : ℕ) : ℤ) := by
  have hε : (0 : ℤ) ≤ ((2 ^ (q - b * l) / 2 : ℕ) : ℤ) := Nat.cast_nonneg _
  have hn := abs_negacyclicMul_le s (fun j => gadgetDigitRound word q B b l (c.a j).val) hε hs
    (fun j => abs_le_two_pow_div_two (gadgetDigitRound_abs hB hb hl hq _)) k
  have hbk := abs_le_two_pow_div_two (gadgetDigitRound_abs hB hb hl hq (c.b k).val)
  calc _ ≤ |gadgetDigitRound word q B b l (c.b k).val| +
        |negacyclicMul s (fun j => gadgetDigitRound word q B b l (c.a j).val) k| := abs_sub _ _
    _ ≤ _ := by linarith

/-- With a TRGSW of `μ` as in `trlwePhase_externalProduct_trgsw`, whose rows'
noise `E` is an integer at most `β` in each coefficient, and a secret `s` with
coefficients in `[-1, 1]`, the phase of the external product is `μ` times the
TRLWE's phase plus an integer error `err` with
`|err j| ≤ 2 * l * N * (B / 2) * β + μ * (1 + N) * (2^(q - b * l) / 2)`. -/
theorem trlwePhase_externalProduct_bound {word q B b μ β : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b)
    (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
    (hP : P.Sums (2 * l) (B / 2)) (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1)
    (trgsw : Trgsw (ZMod (2 ^ q)) N l) (c : Trlwe (ZMod (2 ^ q)) N)
    (E : Fin (2 * l) → Fin N → ℤ) (hE : ∀ r j, |E r j| ≤ β)
    (hA : ∀ i : Fin l, trlwePhase (fun j => (s j : ZMod (2 ^ q))) (trgsw (Trgsw.rowA i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j => (E (Trgsw.rowA i) j : ZMod (2 ^ q))) -
          C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)) *
            toPoly (fun j => (s j : ZMod (2 ^ q)))))
    (hR : ∀ i : Fin l, trlwePhase (fun j => (s j : ZMod (2 ^ q))) (trgsw (Trgsw.rowB i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j => (E (Trgsw.rowB i) j : ZMod (2 ^ q))) +
          C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)))) :
    ∃ err : Fin N → ℤ,
      (∀ j, |err j| ≤ 2 * l * N * ((B / 2 : ℕ) : ℤ) * β +
        μ * (1 + N) * ((2 ^ (q - b * l) / 2 : ℕ) : ℤ)) ∧
      trlwePhase (fun j => (s j : ZMod (2 ^ q))) (externalProduct q P word B l trgsw c) =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N) (C (μ : ZMod (2 ^ q))) *
            trlwePhase (fun j => (s j : ZMod (2 ^ q))) c +
          Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
            (toPoly (fun j => (err j : ZMod (2 ^ q)))) := by
  refine ⟨fun j => extProdNoise word q B l c E j + μ * extProdRound word q B b l s c j,
    fun k => ?_, trlwePhase_externalProduct_err hB hb hl hq P hP s trgsw c E hA hR⟩
  have h1 := abs_extProdNoise_le hB hb hl hq c E hE k
  have h2 := abs_extProdRound_le hB hb hl hq s hs c k
  calc |extProdNoise word q B l c E k + μ * extProdRound word q B b l s c k|
      ≤ |extProdNoise word q B l c E k| + |(μ : ℤ) * extProdRound word q B b l s c k| :=
        abs_add_le _ _
    _ ≤ _ := by
        rw [abs_mul, abs_of_nonneg (a := (μ : ℤ)) (Nat.cast_nonneg μ)]
        have := mul_le_mul_of_nonneg_left h2 (Nat.cast_nonneg (α := ℤ) μ)
        linarith

end Torqus

end
