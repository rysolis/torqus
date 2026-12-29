/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Algebra.Schoolbook

/-!
# The PolyMul contract

What `poly_mul_traits` (`include/torqus/algebra/poly_mul.hpp`) does with a polynomial
multiplication scheme, and what the scheme has to compute for the external
product to be right: summing products through `forward`, `multiply` and
`inverse` gives the sum of the negacyclic products. `SchoolbookPolyMul` meets
it for any number of products. A scheme brought in from outside (an NTT, say)
meets it by proving `PolyMul.Sums` for itself.
-/

@[expose] public section

namespace Torqus

open Polynomial

universe u

variable {R : Type u} [CommRing R] {N : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare each definition with `include/torqus/algebra/poly_mul.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- A polynomial multiplication scheme as `poly_mul_traits<PolyMul>` uses it.
`Lhs` and `Rhs` are what `forward` makes of a `Poly<uint_for_t<Torus>, N>` and
of a `Poly<Torus, N>`, and `Acc` is `accumulator_type`. For a scheme without
`forward` or `inverse`, `poly_mul_traits` returns the argument unchanged.

```cpp
// acc = 0
// acc += multiply(forward(lhs), forward(rhs))   (for each pair)
// result = inverse(acc)
``` -/
structure PolyMul (R : Type u) (N : ℕ) where
  /-- What `forward` makes of a `Poly<uint_for_t<Torus>, N>`. -/
  Lhs : Type u
  /-- What `forward` makes of a `Poly<Torus, N>`. -/
  Rhs : Type u
  /-- `accumulator_type<Torus, N>`. -/
  Acc : Type u
  /-- `forward` on a `Poly<uint_for_t<Torus>, N>`. -/
  forwardLhs : (Fin N → R) → Lhs
  /-- `forward` on a `Poly<Torus, N>`. -/
  forwardRhs : (Fin N → R) → Rhs
  /-- A value-initialized `accumulator_type<Torus, N>`. -/
  zero : Acc
  /-- `acc += multiply(lhs, rhs)`. -/
  mulAdd : Acc → Lhs → Rhs → Acc
  /-- `inverse(acc)`, as the `Poly<Torus, N>` it is or evaluates to. -/
  inverse : Acc → Fin N → R

/-- `SchoolbookPolyMul`: no `forward` or `inverse`, a `Poly<Torus, N>`
accumulator, and `acc += multiply(lhs, rhs)` is `acc += lhs * rhs`, which is
`schoolbookAddAssign`.

```cpp
struct SchoolbookPolyMul {
  template <typename Lhs, typename Rhs>
  static auto multiply(const Lhs& lhs, const Rhs& rhs) {
    return SchoolbookPolyMulExpr<Lhs, Rhs>(lhs, rhs);
  }
};
``` -/
def schoolbookPolyMul (R : Type u) [CommRing R] (N : ℕ) : PolyMul R N where
  Lhs := Fin N → R
  Rhs := Fin N → R
  Acc := Fin N → R
  forwardLhs := id
  forwardRhs := id
  zero := 0
  mulAdd acc lhs rhs := schoolbookAddAssign lhs rhs acc
  inverse := id

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: specification

The objects the results are stated in. Check each against its docstring.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- The sum, through `P`, of the products of the pairs in `ps`, each an lhs of
integer coefficients and an rhs: `acc = 0`, `acc += multiply(forward(lhs),
forward(rhs))` for each pair in order, then `inverse(acc)`. -/
def PolyMul.sum (P : PolyMul R N) (ps : List ((Fin N → ℤ) × (Fin N → R))) : Fin N → R :=
  P.inverse (ps.foldl
    (fun acc p => P.mulAdd acc (P.forwardLhs (fun i => (p.1 i : R))) (P.forwardRhs p.2))
    P.zero)

/-- The contract, `poly_mul_traits::can_accumulate<Torus, N, terms, bound>`'s
meaning: a sum of at most `terms` products, whose lhs coefficients have
absolute value at most `bound`, is the sum of their products in
`R[X] ⧸ (X^N + 1)`. -/
def PolyMul.Sums (P : PolyMul R N) (terms bound : ℕ) : Prop :=
  ∀ ps : List ((Fin N → ℤ) × (Fin N → R)), ps.length ≤ terms →
    (∀ p ∈ ps, ∀ i, |p.1 i| ≤ bound) →
    Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly (P.sum ps)) =
      (ps.map (fun p => Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly (fun i => (p.1 i : R))) *
        Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly p.2))).sum

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

private theorem schoolbook_foldl (ps : List ((Fin N → ℤ) × (Fin N → R))) (acc : Fin N → R) :
    Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly (ps.foldl
      (fun acc p => schoolbookAddAssign (fun i => (p.1 i : R)) p.2 acc) acc)) =
      Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly acc) +
        (ps.map (fun p => Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly (fun i => (p.1 i : R))) *
          Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly p.2))).sum := by
  induction ps generalizing acc with
  | nil => simp
  | cons p ps ih =>
    rw [List.foldl_cons, ih, schoolbookAddAssign_spec, List.map_cons, List.sum_cons, map_add,
      map_mul]
    ring

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `SchoolbookPolyMul` meets the contract for any number of products and any
bound. -/
theorem schoolbookPolyMul_sums (terms bound : ℕ) :
    (schoolbookPolyMul R N).Sums terms bound := by
  intro ps _ _
  have h := schoolbook_foldl ps (0 : Fin N → R)
  have h0 : toPoly (0 : Fin N → R) = 0 := by simp [toPoly]
  rw [h0, map_zero, zero_add] at h
  exact h

end Torqus

end
