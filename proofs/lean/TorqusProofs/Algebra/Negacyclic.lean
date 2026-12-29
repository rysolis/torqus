/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import Mathlib

/-!
# The negacyclic product

A `Poly<T, N>` holds the coefficients of a polynomial in `R[X] ⧸ (X^N + 1)`.
This file defines that ring and that polynomial, and proves the facts about
products in the ring that the other files' proofs use.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {R : Type*} [CommRing R] {N : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: specification

The objects the results are stated in. Check each against its docstring.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- The polynomial a `Poly<T, N>` holds: `a i` is the coefficient of `X^i`. -/
noncomputable def toPoly (a : Fin N → R) : R[X] :=
  ∑ i : Fin N, C (a i) * X ^ (i : ℕ)

/-- The ideal `(X^N + 1)`, so that `R[X] ⧸ negacyclicIdeal R N` is the ring a
TRLWE is over. The sign is `+`: with `X^N - 1` it would be the cyclic ring. -/
noncomputable abbrev negacyclicIdeal (R : Type*) [CommRing R] (N : ℕ) :
    Ideal R[X] :=
  Ideal.span {X ^ N + 1}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `a * b mod (X^N + 1)`, coefficient by coefficient: a product `a i * b j`
lands on `X^(i + j)` when `i + j < N`, and on `X^(i + j - N)` negated
otherwise, as `X^N = -1`. -/
def negacyclicMul (a b : Fin N → R) : Fin N → R := fun k =>
  ∑ i : Fin N, ∑ j : Fin N,
    if (i : ℕ) + j = k then a i * b j
    else if (i : ℕ) + j = k + N then -(a i * b j)
    else 0

/-- Coefficient `k` of what `a i * b j` adds to `negacyclicMul a b`. -/
private def negacyclicTerm (a b : Fin N → R) (i j k : Fin N) : R :=
  if (i : ℕ) + j = k then a i * b j
  else if (i : ℕ) + j = k + N then -(a i * b j)
  else 0

private theorem sum_negacyclicTerm (a b : Fin N → R) (i j : Fin N) :
    ∑ k : Fin N, C (negacyclicTerm a b i j k) * X ^ (k : ℕ) =
      if (i : ℕ) + j < N then C (a i * b j) * X ^ ((i : ℕ) + j)
      else -(C (a i * b j) * X ^ ((i : ℕ) + j - N)) := by
  have := i.isLt
  have := j.isLt
  split_ifs with h
  · rw [Finset.sum_eq_single ⟨i + j, h⟩]
    · simp [negacyclicTerm]
    · intro k _ hk
      have h₁ : (i : ℕ) + j ≠ k := fun e => hk (Fin.ext e.symm)
      have h₂ : (i : ℕ) + j ≠ k + N := by omega
      simp [negacyclicTerm, h₁, h₂]
    · simp
  · rw [Finset.sum_eq_single ⟨i + j - N, by omega⟩]
    · have h₁ : (i : ℕ) + j ≠ i + j - N := by omega
      have h₂ : (i : ℕ) + j = i + j - N + N := by omega
      simp [negacyclicTerm, h₁, ← h₂]
    · intro k _ hk
      have := k.isLt
      have h₁ : (i : ℕ) + j ≠ k := by omega
      have h₂ : (i : ℕ) + j ≠ k + N := fun e => hk (Fin.ext (by simp; omega))
      simp [negacyclicTerm, h₁, h₂]
    · simp

theorem toPoly_add (a b : Fin N → R) : toPoly (a + b) = toPoly a + toPoly b := by
  simp only [toPoly, Pi.add_apply, map_add, add_mul, Finset.sum_add_distrib]

theorem toPoly_add' (a b : Fin N → R) :
    toPoly (fun i => a i + b i) = toPoly a + toPoly b :=
  toPoly_add a b

theorem toPoly_sub' (a b : Fin N → R) :
    toPoly (fun i => a i - b i) = toPoly a - toPoly b := by
  simp only [toPoly, map_sub, sub_mul, Finset.sum_sub_distrib]

theorem toPoly_sub (a b : Fin N → R) : toPoly (a - b) = toPoly a - toPoly b :=
  toPoly_sub' a b

theorem toPoly_mul_left (x : R) (f : Fin N → R) :
    toPoly (fun j => x * f j) = C x * toPoly f := by
  simp only [toPoly, map_mul, Finset.mul_sum, mul_assoc]

theorem toPoly_smul (x : R) (f : Fin N → R) : toPoly (x • f) = C x * toPoly f :=
  toPoly_mul_left x f

theorem toPoly_sum {ι : Type*} (s : Finset ι) (f : ι → Fin N → R) :
    toPoly (fun j => ∑ i ∈ s, f i j) = ∑ i ∈ s, toPoly (f i) := by
  simp only [toPoly, map_sum, Finset.sum_mul]
  exact Finset.sum_comm

theorem toPoly_finsetSum {ι : Type*} (s : Finset ι) (f : ι → Fin N → R) :
    toPoly (∑ i ∈ s, f i) = ∑ i ∈ s, toPoly (f i) := by
  rw [← toPoly_sum]
  congr 1
  funext j
  simp [Finset.sum_apply]

/-- `X^N = -1` in `R[X] ⧸ (X^N + 1)`. -/
theorem mk_X_pow_N :
    Ideal.Quotient.mk (negacyclicIdeal R N) (X ^ N) = -1 := by
  have : Ideal.Quotient.mk (negacyclicIdeal R N) (X ^ N + 1) = 0 :=
    Ideal.Quotient.eq_zero_iff_mem.mpr (Ideal.subset_span rfl)
  rw [map_add, map_one] at this
  exact eq_neg_of_add_eq_zero_left this

/-- `X^n = (-1)^(n / N) * X^(n % N)` in `R[X] ⧸ (X^N + 1)`. -/
theorem mk_X_pow (n : ℕ) :
    Ideal.Quotient.mk (negacyclicIdeal R N) (X ^ n) =
      (-1) ^ (n / N) * Ideal.Quotient.mk (negacyclicIdeal R N) (X ^ (n % N)) := by
  conv_lhs => rw [← Nat.div_add_mod n N, pow_add, pow_mul, map_mul,
    map_pow _ (X ^ N), mk_X_pow_N]

/-- `negacyclicMul` is the product in `R[X] ⧸ (X^N + 1)`. -/
theorem negacyclicMul_spec (a b : Fin N → R) :
    Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly (negacyclicMul a b)) =
      Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly a * toPoly b) := by
  have lhs : toPoly (negacyclicMul a b) =
      ∑ i, ∑ j, ∑ k : Fin N, C (negacyclicTerm a b i j k) * X ^ (k : ℕ) := by
    simp only [toPoly, negacyclicMul, map_sum, Finset.sum_mul]
    rw [Finset.sum_comm]
    refine Finset.sum_congr rfl fun i _ => ?_
    rw [Finset.sum_comm]
    rfl
  have rhs : toPoly a * toPoly b =
      ∑ i, ∑ j, C (a i * b j) * X ^ ((i : ℕ) + j) := by
    simp only [toPoly, Finset.sum_mul_sum]
    refine Finset.sum_congr rfl fun i _ => Finset.sum_congr rfl fun j _ => ?_
    rw [C_mul, pow_add]
    ring
  rw [lhs, rhs, map_sum, map_sum]
  refine Finset.sum_congr rfl fun i _ => ?_
  rw [map_sum, map_sum]
  refine Finset.sum_congr rfl fun j _ => ?_
  rw [sum_negacyclicTerm]
  split_ifs with h
  · rfl
  · have : (i : ℕ) + j = (i + j - N) + N := by omega
    conv_rhs => rw [this, pow_add]
    simp only [map_neg, map_mul, mk_X_pow_N]
    ring

end Torqus

end
