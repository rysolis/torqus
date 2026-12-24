/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Negacyclic

/-!
# `SchoolbookPolyMul`

The double loop of `accumulate_impl<SchoolbookPolyMulExpr>::apply`, and the
`add_op` and `sub_op` that `Poly` passes it for `+=` and for `-=`. For a
`ModTorus<QBit>`, `R` is `ZMod (2^QBit)`.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {R : Type*} [CommRing R] {N : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare each definition with `include/algebra/detail/schoolbook_poly_mul.hpp`
and `include/algebra/poly.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- Iteration `(i, j)` of the loop: apply `addOp` to `out[i + j]` and `a i * b j`
when `i + j < N`, else `subOp` to `out[i + j - N]` and `a i * b j`.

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
def schoolbookStep (addOp subOp : R → R → R) (a b out : Fin N → R) (i j : Fin N) :
    Fin N → R :=
  let term := a i * b j
  if h : (i : ℕ) + j < N then
    Function.update out ⟨i + j, h⟩ (addOp (out ⟨i + j, h⟩) term)
  else
    Function.update out ⟨i + j - N, by omega⟩ (subOp (out ⟨i + j - N, by omega⟩) term)

/-- `out` after the loop: `schoolbookStep` for each `i`, then each `j`.

```cpp
for (size_t i = 0; i < N; ++i) {
  for (size_t j = 0; j < N; ++j) {
    // schoolbookStep addOp subOp a b out i j
  }
}
``` -/
def schoolbookAccumulate (addOp subOp : R → R → R) (a b out : Fin N → R) : Fin N → R :=
  (List.finRange N).foldl (fun out i =>
    (List.finRange N).foldl (fun out j => schoolbookStep addOp subOp a b out i j) out) out

/-- `out += a * b`: the loop with the `add_op` and `sub_op` of
`Poly::operator+=(const Expr&)`. A `Poly` constructed or assigned from `a * b`
is this with `out = 0`.

```cpp
[](auto x, const auto& y) {
  x = static_cast<value_type>(x) + static_cast<value_type>(y);
},
[](auto x, const auto& y) {
  x = static_cast<value_type>(x) - static_cast<value_type>(y);
}
``` -/
def schoolbookAddAssign (a b out : Fin N → R) : Fin N → R :=
  schoolbookAccumulate (· + ·) (· - ·) a b out

/-- `out -= a * b`: the loop with the `add_op` and `sub_op` of
`Poly::operator-=(const Expr&)`.

```cpp
[](auto x, const auto& y) {
  x = static_cast<value_type>(x) - static_cast<value_type>(y);
},
[](auto x, const auto& y) {
  x = static_cast<value_type>(x) + static_cast<value_type>(y);
}
``` -/
def schoolbookSubAssign (a b out : Fin N → R) : Fin N → R :=
  schoolbookAccumulate (· - ·) (· + ·) a b out

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- What iteration `(i, j)` adds to `out` when `addOp` adds. -/
private def schoolbookTerm (a b : Fin N → R) (i j : Fin N) : Fin N → R :=
  fun k =>
    if (i : ℕ) + j = k then a i * b j
    else if (i : ℕ) + j = k + N then -(a i * b j)
    else 0

private theorem schoolbookStep_eq {addOp subOp : R → R → R} (s : R)
    (hadd : ∀ x y, addOp x y = x + s * y) (hsub : ∀ x y, subOp x y = x - s * y)
    (a b out : Fin N → R) (i j : Fin N) :
    schoolbookStep addOp subOp a b out i j = out + fun k => s * schoolbookTerm a b i j k := by
  funext k
  have := i.isLt
  have := j.isLt
  unfold schoolbookStep schoolbookTerm
  by_cases h : (i : ℕ) + j < N <;>
    simp only [h, ↓reduceDIte, Function.update_apply, Pi.add_apply, hadd, hsub] <;>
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

/-- The loop adds `s` times the negacyclic product to `out`, coefficient by
coefficient, when `addOp` adds `s * y` and `subOp` subtracts it. -/
private theorem schoolbookAccumulate_eq {addOp subOp : R → R → R} (s : R)
    (hadd : ∀ x y, addOp x y = x + s * y) (hsub : ∀ x y, subOp x y = x - s * y)
    (a b out : Fin N → R) :
    schoolbookAccumulate addOp subOp a b out = out + fun k => s * negacyclicMul a b k := by
  simp only [schoolbookAccumulate, schoolbookStep_eq s hadd hsub, foldl_add_eq,
    ← List.ofFn_eq_map, List.sum_ofFn]
  congr 1
  funext k
  simp [negacyclicMul, schoolbookTerm, Finset.sum_apply, Finset.mul_sum]

private theorem toPoly_mul_left (s : R) (c : Fin N → R) :
    toPoly (fun k => s * c k) = C s * toPoly c := by
  simp only [toPoly, map_mul, Finset.mul_sum, mul_assoc]

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `out += a * b` adds `a * b` in `R[X] ⧸ (X^N + 1)` to `out`. -/
theorem schoolbookAddAssign_spec (a b out : Fin N → R) :
    Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly (schoolbookAddAssign a b out)) =
      Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly out + toPoly a * toPoly b) := by
  rw [schoolbookAddAssign, schoolbookAccumulate_eq 1 (fun _ _ => by ring) (fun _ _ => by ring),
    toPoly_add, toPoly_mul_left, map_add, map_add, map_mul, negacyclicMul_spec, map_one,
    map_one, one_mul]

/-- `out -= a * b` subtracts `a * b` in `R[X] ⧸ (X^N + 1)` from `out`. -/
theorem schoolbookSubAssign_spec (a b out : Fin N → R) :
    Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly (schoolbookSubAssign a b out)) =
      Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly out - toPoly a * toPoly b) := by
  rw [schoolbookSubAssign,
    schoolbookAccumulate_eq (-1) (fun _ _ => by ring) (fun _ _ => by ring), toPoly_add,
    toPoly_mul_left, map_add, map_sub, map_mul, negacyclicMul_spec, map_neg, map_one,
    map_neg, map_one]
  ring

end Torqus

end
