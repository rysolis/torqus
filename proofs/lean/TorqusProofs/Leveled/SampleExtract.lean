/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Leveled.Phase

/-!
# `SampleExtract`

`leveled::SampleExtract`: the TLWE, under the TRLWE's secret, whose phase is
coefficient `p` of the TRLWE's phase.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {R : Type*} [CommRing R] {N : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare each definition with `include/torqus/operation/leveled/sample_extract.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `SampleExtract::exec_impl(trlwe, p)`. The `TLWE` constructor taking a
function sets `a()[i]` to `f(i)`. The `if` gives Lean the bounds it needs to
index: `p - i < N` when `i ≤ p`, and `N + p - i < N` when `p < i`.

```cpp
assert(p < N);
TLWE<Torus, N> tlwe([&trlwe, p](std::size_t i) {
  if (i <= p) {
    return static_cast<Torus>(trlwe.a()[p - i]);
  } else {
    return -static_cast<Torus>(trlwe.a()[N + p - i]);
  }
});
tlwe.b() = static_cast<Torus>(trlwe.b()[p]);
return tlwe;
``` -/
def sampleExtract (c : Trlwe R N) (p : Fin N) : Tlwe R N :=
  ⟨fun i =>
    if h : (i : ℕ) ≤ p then c.a ⟨p - i, by omega⟩
    else -c.a ⟨N + p - i, by omega⟩,
   c.b p⟩

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

theorem monic_X_pow_add_one (hN : N ≠ 0) : (X ^ N + 1 : R[X]).Monic := by
  simpa using monic_X_pow_add_C (1 : R) hN

theorem coeff_toPoly (f : Fin N → R) (k : Fin N) : (toPoly f).coeff k = f k := by
  simp only [toPoly, finsetSum_coeff, coeff_C_mul_X_pow]
  rw [Finset.sum_eq_single k (fun j _ hj => by simp [Fin.val_eq_val, Ne.symm hj])
    (fun h => absurd (Finset.mem_univ k) h)]
  simp

/-- `toPoly f` has degree below `N`, so it is its own remainder. -/
theorem toPoly_modByMonic (hN : N ≠ 0) (f : Fin N → R) : toPoly f %ₘ (X ^ N + 1) = toPoly f := by
  rcases subsingleton_or_nontrivial R with hR | hR
  · exact Subsingleton.elim _ _
  rw [(modByMonic_eq_self_iff (monic_X_pow_add_one hN)).mpr]
  rw [show (X ^ N + 1 : R[X]) = X ^ N + C 1 by simp,
    degree_X_pow_add_C (Nat.pos_of_ne_zero hN)]
  exact degree_sum_fin_lt _

/-- Term `i` of `negacyclicMul s c.a p` is `s i` times `a()[i]` of
`sampleExtract c p`. -/
private theorem negacyclicMul_row (s : Fin N → R) (c : Trlwe R N) (p i : Fin N) :
    (∑ j : Fin N,
      if (i : ℕ) + j = p then s i * c.a j
      else if (i : ℕ) + j = p + N then -(s i * c.a j) else 0) =
      s i * (sampleExtract c p).a i := by
  have := p.isLt
  have := i.isLt
  simp only [sampleExtract]
  split_ifs with h
  · rw [Finset.sum_eq_single ⟨p - i, by omega⟩]
    · simp only; rw [ite_eq_left_of_eq_true _ _ (eq_true (by omega))]
    · intro j _ hj
      have h₁ : (i : ℕ) + j ≠ p := fun e => hj (Fin.ext (by simp; omega))
      have h₂ : (i : ℕ) + j ≠ p + N := by omega
      simp [h₁, h₂]
    · simp
  · rw [Finset.sum_eq_single ⟨N + p - i, by omega⟩]
    · simp only; rw [ite_eq_right_of_eq_false _ _ (eq_false (by omega)),
        ite_eq_left_of_eq_true _ _ (eq_true (by omega)), mul_neg]
    · intro j _ hj
      have := j.isLt
      have h₁ : (i : ℕ) + j ≠ p := by omega
      have h₂ : (i : ℕ) + j ≠ p + N := fun e => hj (Fin.ext (by simp; omega))
      simp [h₁, h₂]
    · simp

private theorem tlwePhase_sampleExtract_eq (s : Fin N → R) (c : Trlwe R N) (p : Fin N) :
    tlwePhase s (sampleExtract c p) = c.b p - negacyclicMul s c.a p := by
  simp only [tlwePhase, negacyclicMul, negacyclicMul_row]
  rfl

private theorem modByMonic_phase [Nontrivial R] (hN : N ≠ 0) (s : Fin N → R)
    (c : Trlwe R N) :
    (toPoly c.b - toPoly s * toPoly c.a) %ₘ (X ^ N + 1) =
      toPoly (fun k => c.b k - negacyclicMul s c.a k) := by
  have hg := monic_X_pow_add_one (R := R) hN
  have hdvd : X ^ N + 1 ∣
      (toPoly c.b - toPoly s * toPoly c.a) - toPoly (fun k => c.b k - negacyclicMul s c.a k) := by
    rw [← Ideal.mem_span_singleton, ← Ideal.Quotient.eq]
    have h := negacyclicMul_spec s c.a
    have hsub : toPoly (fun k => c.b k - negacyclicMul s c.a k) =
        toPoly c.b - toPoly (negacyclicMul s c.a) := by
      simp only [toPoly, map_sub, sub_mul, Finset.sum_sub_distrib]
    rw [hsub, map_sub, map_sub, h, map_mul]
  rw [modByMonic_eq_of_dvd_sub hg hdvd, (modByMonic_eq_self_iff hg).mpr]
  rw [show (X ^ N + 1 : R[X]) = X ^ N + C 1 by simp,
    degree_X_pow_add_C (Nat.pos_of_ne_zero hN)]
  exact degree_sum_fin_lt _

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- Under the TRLWE's secret `s`, the phase of `sampleExtract c p` is
coefficient `p` of the TRLWE's phase: of `q %ₘ (X^N + 1)`, the remainder of
degree below `N` of any polynomial `q` whose class in `R[X] ⧸ (X^N + 1)` the
phase is. -/
theorem tlwePhase_sampleExtract (s : Fin N → R) (c : Trlwe R N) (p : Fin N) (q : R[X])
    (hq : trlwePhase s c = Ideal.Quotient.mk (negacyclicIdeal R N) q) :
    tlwePhase s (sampleExtract c p) = (q %ₘ (X ^ N + 1)).coeff p := by
  rcases subsingleton_or_nontrivial R with hR | hR
  · exact Subsingleton.elim _ _
  have hN : N ≠ 0 := by have := p.isLt; omega
  have hdvd : X ^ N + 1 ∣ q - (toPoly c.b - toPoly s * toPoly c.a) := by
    rw [← Ideal.mem_span_singleton, ← Ideal.Quotient.eq]
    exact hq.symm
  rw [modByMonic_eq_of_dvd_sub (monic_X_pow_add_one hN) hdvd, modByMonic_phase hN,
    coeff_toPoly, tlwePhase_sampleExtract_eq]

end Torqus

end
