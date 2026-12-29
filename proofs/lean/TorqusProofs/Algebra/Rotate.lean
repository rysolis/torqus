/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Algebra.Negacyclic

/-!
# `rotate`

`RotateExpr::operator[]`: coefficient `i` of `X^m * p mod (X^N + 1)`.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {R : Type*} [CommRing R] {N : ℕ} [NeZero N]

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare each definition with `include/torqus/algebra/rotate.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- Coefficient `i` of `X^m * p mod (X^N + 1)`, read as `RotateExpr` reads it.

```cpp
RotateExpr(const Poly<T, N>& p, uint32_t m) : p_(p), m_(m % (2 * N)) {}

T operator[](size_t i) const {
  const size_t j = (i + (std::size_t{2} * N) - m_) % N;
  const bool neg = (((j + m_) / N) & 1U) != 0;
  return neg ? -p_[j] : p_[j];
}
``` -/
def rotate (p : Fin N → R) (m : ℕ) : Fin N → R := fun i =>
  let m' := m % (2 * N)
  let j : Fin N := ⟨((i : ℕ) + 2 * N - m') % N, Nat.mod_lt _ (NeZero.pos N)⟩
  if ((j : ℕ) + m') / N % 2 = 1 then -p j else p j

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- The coefficient of `p` that `rotate p m` reads for coefficient `i`. -/
private def rotateSrc (m : ℕ) (i : Fin N) : Fin N :=
  ⟨((i : ℕ) + 2 * N - m % (2 * N)) % N, Nat.mod_lt _ (NeZero.pos N)⟩

private theorem rotate_eq (p : Fin N → R) (m : ℕ) (i : Fin N) :
    rotate p m i =
      if ((rotateSrc m i : ℕ) + m % (2 * N)) / N % 2 = 1 then -p (rotateSrc m i)
      else p (rotateSrc m i) := rfl

private theorem rotateSrc_add_mod (m : ℕ) (i : Fin N) :
    ((rotateSrc m i : ℕ) + m % (2 * N)) % N = i := by
  have hN := NeZero.pos N
  have hm : m % (2 * N) < 2 * N := Nat.mod_lt _ (by omega)
  simp only [rotateSrc]
  rw [Nat.mod_add_mod, Nat.sub_add_cancel (by omega),
    show (i : ℕ) + 2 * N = i + N * 2 by ring, Nat.add_mul_mod_self_left,
    Nat.mod_eq_of_lt i.isLt]

private theorem rotateSrc_bijective (m : ℕ) :
    Function.Bijective (rotateSrc (N := N) m) := by
  refine Finite.injective_iff_bijective.mp fun i i' h => Fin.ext ?_
  rw [← rotateSrc_add_mod m i, ← rotateSrc_add_mod m i', h]

omit [NeZero N] in
/-- `X^(2N) = 1`, so only `m % (2N)` matters. -/
private theorem mk_X_pow_add (m j : ℕ) :
    Ideal.Quotient.mk (negacyclicIdeal R N) (X ^ (j + m)) =
      Ideal.Quotient.mk (negacyclicIdeal R N) (X ^ (j + m % (2 * N))) := by
  have hX : (X : R[X]) ^ (j + m) =
      X ^ (j + m % (2 * N)) * (X ^ N) ^ (2 * (m / (2 * N))) := by
    conv_lhs => rw [← Nat.mod_add_div m (2 * N)]
    rw [← pow_mul, ← pow_add]
    ring_nf
  rw [hX, map_mul, map_pow _ (X ^ N), mk_X_pow_N, pow_mul]
  ring

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `rotate p m` is `X^m * p` in `R[X] ⧸ (X^N + 1)`. -/
theorem rotate_spec (p : Fin N → R) (m : ℕ) :
    Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly (rotate p m)) =
      Ideal.Quotient.mk (negacyclicIdeal R N) (X ^ m * toPoly p) := by
  simp only [toPoly, Finset.mul_sum, map_sum]
  refine Fintype.sum_bijective (rotateSrc (N := N) m)
    (rotateSrc_bijective (N := N) m) _ _ fun i => ?_
  have key := (mk_X_pow_add (R := R) m (rotateSrc m i)).trans (mk_X_pow (N := N) _)
  rw [rotateSrc_add_mod] at key
  rw [show X ^ m * (C (p (rotateSrc m i)) * X ^ (rotateSrc m i : ℕ)) =
      C (p (rotateSrc m i)) * X ^ ((rotateSrc m i : ℕ) + m) by ring]
  conv_rhs => rw [map_mul, key, neg_one_pow_eq_pow_mod_two]
  rw [map_mul, rotate_eq]
  rcases Nat.mod_two_eq_zero_or_one (((rotateSrc m i : ℕ) + m % (2 * N)) / N) with h | h <;>
    rw [h] <;> split_ifs with hc <;>
    first
      | (exfalso; omega)
      | ring1
      | (rw [map_neg, map_neg]; ring1)

end Torqus

end
