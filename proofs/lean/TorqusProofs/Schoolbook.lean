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

/-- Iteration `j` of the first inner loop: apply `addOp` to `out[i + j]` and
`a i * b j`. The `if` only gives Lean the bounds it needs to index; the loop's
range `j < N - i` keeps it true, as the results show.

```cpp
const auto term = static_cast<lhs_type::value_type>(lhs[i]) *
                  static_cast<rhs_type::value_type>(rhs[j]);
add_op(out[i + j], term);
``` -/
def schoolbookAddStep (addOp : R → R → R) (a b out : Fin N → R) (i : Fin N) (j : ℕ) :
    Fin N → R :=
  if h : (i : ℕ) + j < N then
    let term := a i * b ⟨j, by omega⟩
    Function.update out ⟨i + j, h⟩ (addOp (out ⟨i + j, h⟩) term)
  else out

/-- Iteration `j` of the second inner loop: apply `subOp` to `out[i + j - N]`
and `a i * b j`. The `if` only gives Lean the bounds it needs to index; the
loop's range `N - i ≤ j < N` keeps it true, as the results show.

```cpp
const auto term = static_cast<lhs_type::value_type>(lhs[i]) *
                  static_cast<rhs_type::value_type>(rhs[j]);
sub_op(out[i + j - N], term);
``` -/
def schoolbookSubStep (subOp : R → R → R) (a b out : Fin N → R) (i : Fin N) (j : ℕ) :
    Fin N → R :=
  if h : j < N ∧ N ≤ (i : ℕ) + j then
    let term := a i * b ⟨j, h.1⟩
    Function.update out ⟨i + j - N, by omega⟩ (subOp (out ⟨i + j - N, by omega⟩) term)
  else out

/-- `out` after the loops: for each `i`, `schoolbookAddStep` for each `j` from
`0` to `N - i - 1`, then `schoolbookSubStep` for each `j` from `N - i` to
`N - 1`. `List.range' (N - i) i` is `[N - i, …, N - 1]`.

```cpp
for (size_t i = 0; i < N; ++i) {
  for (size_t j = 0; j < N - i; ++j) {
    // schoolbookAddStep addOp a b out i j
  }
  for (size_t j = N - i; j < N; ++j) {
    // schoolbookSubStep subOp a b out i j
  }
}
``` -/
def schoolbookAccumulate (addOp subOp : R → R → R) (a b out : Fin N → R) : Fin N → R :=
  (List.finRange N).foldl (fun out (i : Fin N) =>
    let out := (List.range (N - i)).foldl (fun out j => schoolbookAddStep addOp a b out i j) out
    (List.range' (N - i) i).foldl (fun out j => schoolbookSubStep subOp a b out i j) out) out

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

/-- What iteration `(i, j)` adds to `out` when `addOp` adds; nothing when
`j ≥ N`. -/
private def schoolbookTerm (a b : Fin N → R) (i : Fin N) (j : ℕ) : Fin N → R :=
  fun k =>
    if h : j < N then
      if (i : ℕ) + j = k then a i * b ⟨j, h⟩
      else if (i : ℕ) + j = k + N then -(a i * b ⟨j, h⟩)
      else 0
    else 0

private theorem schoolbookAddStep_eq {addOp : R → R → R} (s : R)
    (hadd : ∀ x y, addOp x y = x + s * y) (a b out : Fin N → R) (i : Fin N) {j : ℕ}
    (hj : j < N - i) :
    schoolbookAddStep addOp a b out i j = out + fun k => s * schoolbookTerm a b i j k := by
  funext k
  have := k.isLt
  have h : (i : ℕ) + j < N := by omega
  have h' : j < N := by omega
  unfold schoolbookAddStep schoolbookTerm
  simp only [h, h', ↓reduceDIte, Function.update_apply, Pi.add_apply, hadd]
  split_ifs <;> (try subst_vars) <;>
    first
      | ring1
      | (simp only [Fin.ext_iff] at *; omega)
      | contradiction

private theorem schoolbookSubStep_eq {subOp : R → R → R} (s : R)
    (hsub : ∀ x y, subOp x y = x - s * y) (a b out : Fin N → R) (i : Fin N) {j : ℕ}
    (hj : N - i ≤ j ∧ j < N) :
    schoolbookSubStep subOp a b out i j = out + fun k => s * schoolbookTerm a b i j k := by
  funext k
  have := i.isLt
  have := k.isLt
  have h : j < N ∧ N ≤ (i : ℕ) + j := by omega
  unfold schoolbookSubStep schoolbookTerm
  simp only [h, and_self, ↓reduceDIte, Function.update_apply, Pi.add_apply, hsub]
  split_ifs <;> (try subst_vars) <;>
    first
      | ring1
      | (simp only [Fin.ext_iff] at *; omega)

/-- A `foldl` whose every step adds is the sum of what it adds. -/
private theorem foldl_add_eq {α β : Type*} [AddCommMonoid β] (g : β → α → β) (f : α → β)
    (l : List α) (hg : ∀ y ∈ l, ∀ acc, g acc y = acc + f y) (x : β) :
    l.foldl g x = x + (l.map f).sum := by
  induction l generalizing x with
  | nil => simp
  | cons y l ih =>
    simp only [List.foldl_cons, List.map_cons, List.sum_cons]
    rw [hg y (by simp), ih (fun y hy acc => hg y (by simp [hy]) acc), add_assoc]

private theorem range_append_range' (m n : ℕ) :
    List.range m ++ List.range' m n = List.range (m + n) := by
  rw [List.range_eq_range', List.range_eq_range']
  simpa using (List.range'_append_1 (s := 0) (m := m) (n := n))

/-- The two inner loops for one `i` add iteration `(i, j)` for every `j < N`. -/
private theorem schoolbookInner_eq {addOp subOp : R → R → R} (s : R)
    (hadd : ∀ x y, addOp x y = x + s * y) (hsub : ∀ x y, subOp x y = x - s * y)
    (a b out : Fin N → R) (i : Fin N) :
    (List.range' (N - i) i).foldl (fun out j => schoolbookSubStep subOp a b out i j)
        ((List.range (N - i)).foldl (fun out j => schoolbookAddStep addOp a b out i j) out) =
      out + ((List.range N).map fun j k => s * schoolbookTerm a b i j k).sum := by
  have := i.isLt
  rw [foldl_add_eq _ (fun j k => s * schoolbookTerm a b i j k) _
      (fun j hj acc => schoolbookAddStep_eq s hadd a b acc i (List.mem_range.mp hj)),
    foldl_add_eq _ (fun j k => s * schoolbookTerm a b i j k) _
      (fun j hj acc => schoolbookSubStep_eq s hsub a b acc i
        (by rw [List.mem_range'_1] at hj; omega)),
    add_assoc, ← List.sum_append, ← List.map_append, range_append_range',
    Nat.sub_add_cancel this.le]

/-- The loops add `s` times the negacyclic product to `out`, coefficient by
coefficient, when `addOp` adds `s * y` and `subOp` subtracts it. -/
private theorem schoolbookAccumulate_eq {addOp subOp : R → R → R} (s : R)
    (hadd : ∀ x y, addOp x y = x + s * y) (hsub : ∀ x y, subOp x y = x - s * y)
    (a b out : Fin N → R) :
    schoolbookAccumulate addOp subOp a b out = out + fun k => s * negacyclicMul a b k := by
  unfold schoolbookAccumulate
  rw [foldl_add_eq _ (fun i => ((List.range N).map fun j k => s * schoolbookTerm a b i j k).sum)
    _ (fun i _ acc => schoolbookInner_eq s hadd hsub a b acc i)]
  congr 1
  funext k
  rw [← List.map_coe_finRange_eq_range]
  simp only [← List.ofFn_eq_map, List.map_ofFn, Function.comp_def, List.sum_ofFn,
    Finset.sum_apply, schoolbookTerm, Fin.is_lt, ↓reduceDIte, Fin.eta, negacyclicMul,
    Finset.mul_sum]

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
