/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Negacyclic

/-!
# `SchoolbookPolyMul`

The double loop of `accumulate_impl<SchoolbookPolyMulExpr>::apply`, with
`add_op` as `+=` and `sub_op` as `-=`. The C++ unsigned words wrap, so `R` is
`ZMod (2^w)` there.
-/

@[expose] public section

namespace Torqus

variable {R : Type*} [CommRing R] {N : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare each definition with `include/algebra/detail/schoolbook_poly_mul.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- Iteration `(i, j)` of the loop: add `a i * b j` to `out[i + j]` when
`i + j < N`, else subtract it from `out[i + j - N]`.

```cpp
const auto term = static_cast<lhs_type::value_type>(lhs[i]) *
                  static_cast<rhs_type::value_type>(rhs[j]);
const size_t k = i + j;
if (k < N) {
  add_op(out[k], term);
} else {
  sub_op(out[k - N], term);
}
``` -/
def schoolbookStep (a b out : Fin N → R) (i j : Fin N) : Fin N → R :=
  let term := a i * b j
  if h : (i : ℕ) + j < N then
    Function.update out ⟨i + j, h⟩ (out ⟨i + j, h⟩ + term)
  else
    Function.update out ⟨i + j - N, by omega⟩ (out ⟨i + j - N, by omega⟩ - term)

/-- `out` after the loop: `schoolbookStep` for each `i`, then each `j`.

```cpp
for (size_t i = 0; i < N; ++i) {
  for (size_t j = 0; j < N; ++j) {
    // schoolbookStep a b out i j
  }
}
``` -/
def schoolbookAccumulate (a b out : Fin N → R) : Fin N → R :=
  (List.finRange N).foldl (fun out i =>
    (List.finRange N).foldl (fun out j => schoolbookStep a b out i j) out) out

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- What iteration `(i, j)` adds to `out`. -/
private def schoolbookTerm (a b : Fin N → R) (i j : Fin N) : Fin N → R :=
  fun k =>
    if (i : ℕ) + j = k then a i * b j
    else if (i : ℕ) + j = k + N then -(a i * b j)
    else 0

private theorem schoolbookStep_eq (a b out : Fin N → R) (i j : Fin N) :
    schoolbookStep a b out i j = out + schoolbookTerm a b i j := by
  funext k
  have := i.isLt
  have := j.isLt
  unfold schoolbookStep schoolbookTerm
  by_cases h : (i : ℕ) + j < N <;>
    simp only [h, ↓reduceDIte, Function.update_apply, Pi.add_apply] <;>
    split_ifs <;> (try subst_vars) <;>
    first
      | ring1
      | (simp only [Fin.ext_iff] at *; omega)
      | contradiction

/-- A `foldl` that only adds is the sum of what it adds. -/
private theorem foldl_add_eq {α β : Type*} [AddCommMonoid β] (f : α → β)
    (l : List α) (x : β) :
    l.foldl (fun acc y => acc + f y) x = x + (l.map f).sum := by
  induction l generalizing x with
  | nil => simp
  | cons y l ih => simp [ih, add_assoc]

private theorem negacyclicMul_eq_sum (a b : Fin N → R) :
    negacyclicMul a b = ∑ i, ∑ j, schoolbookTerm a b i j := by
  funext k
  simp [negacyclicMul, schoolbookTerm, Finset.sum_apply]

/-- The loop adds the negacyclic product to `out`, coefficient by coefficient. -/
private theorem schoolbookAccumulate_eq (a b out : Fin N → R) :
    schoolbookAccumulate a b out = out + negacyclicMul a b := by
  simp only [schoolbookAccumulate, schoolbookStep_eq, foldl_add_eq,
    ← List.ofFn_eq_map, List.sum_ofFn, negacyclicMul_eq_sum]

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- The loop adds `a * b` in `R[X] ⧸ (X^N + 1)` to `out`. -/
theorem schoolbookAccumulate_spec (a b out : Fin N → R) :
    Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly (schoolbookAccumulate a b out)) =
      Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly out + toPoly a * toPoly b) := by
  rw [schoolbookAccumulate_eq, toPoly_add, map_add, map_add, negacyclicMul_spec]

end Torqus

end
