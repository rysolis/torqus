/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Algebra.Schoolbook
public import TorqusProofs.Algebra.Rotate

/-!
# The phase of a ciphertext

A `TLWE<Torus, n>` and a `TRLWE<Torus, N>`, what `tlwe::decrypt` and
`trlwe::decrypt` compute from them, and `leveled::Add`, `leveled::Sub` and
`rotate` on them. For a `ModTorus<QBit>`, `R` is `ZMod (2^QBit)`; a secret
key's coefficients are taken in `R` as well.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {R : Type*} [CommRing R] {n N : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare each definition with `include/torqus/structure/ciphertext/tlwe.hpp`,
`include/torqus/structure/ciphertext/trlwe.hpp`,
`include/torqus/cryptor/detail/tlwe_cryptor.hpp`,
`include/torqus/cryptor/detail/trlwe_cryptor.hpp`,
`include/torqus/operation/leveled/add.hpp` and
`include/torqus/operation/leveled/sub.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- A `TLWE<Torus, n>`: `a i` is `a()[i]` and `b` is `b()`. -/
structure Tlwe (R : Type*) (n : ℕ) where
  /-- `a()`. -/
  a : Fin n → R
  /-- `b()`. -/
  b : R

/-- A `TRLWE<Torus, N>`: `a i` and `b i` are `a()[i]` and `b()[i]`. -/
structure Trlwe (R : Type*) (N : ℕ) where
  /-- `a()`. -/
  a : Fin N → R
  /-- `b()`. -/
  b : Fin N → R

/-- `tlwe::decrypt`, and `trlwe::decrypt` for a `TLWE<Torus, N>`: `s i` is
`secret[i]`.

```cpp
Torus pt = ct.b();
for (uint32_t i = 0; i < ct.dimension(); ++i) {
  pt -= uint_for_t<Torus>(secret[i]) * static_cast<Torus>(ct.a()[i]);
}
return pt;
``` -/
def tlweDecrypt (s : Fin n → R) (c : Tlwe R n) : R :=
  (List.finRange n).foldl (fun pt i => pt - s i * c.a i) c.b

/-- `trlwe::decrypt` for a `TRLWE<Torus, N>`: `s i` is `secret[i]`. `phase`
starts as a copy of `ct.b()`, and `sub_product_from` applies `-=` with the
product to it, which is `schoolbookSubAssign`.

```cpp
detail::SecretPoly<uint_for_t<Torus>, N> secret_poly(secret.get(),
                                                     secret.get() + N);
Poly<Torus, N> phase = ct.b();
secret_poly.sub_product_from(phase, ct.a());
return phase;
``` -/
def trlweDecrypt (s : Fin N → R) (c : Trlwe R N) : Fin N → R :=
  schoolbookSubAssign s c.a c.b

/-- `leveled::Add` for two `TLWE<Torus, n>`: `lhs` copied, then `+= rhs`.
`Vector::operator+=` adds coefficient by coefficient, in
`simd_ops::add_assign`.

```cpp
TLWE& operator+=(const TLWE& other) {
  a_ += other.a_;
  b_ += other.b_;
  return *this;
}

for (std::size_t i = 0; i < n; ++i) {
  ModTorus<QBit, Word> lhs = static_cast<ModTorus<QBit, Word>>(dst[i]);
  lhs += static_cast<ModTorus<QBit, Word>>(src[i]);
  dst[i] = static_cast<raw_value_type>(lhs);
}
``` -/
def tlweAdd (lhs rhs : Tlwe R n) : Tlwe R n :=
  ⟨fun i => lhs.a i + rhs.a i, lhs.b + rhs.b⟩

/-- `leveled::Sub` for two `TLWE<Torus, n>`: `lhs` copied, then `-= rhs`, as
in `tlweAdd` with `-` for `+` (`simd_ops::sub_assign`). -/
def tlweSub (lhs rhs : Tlwe R n) : Tlwe R n :=
  ⟨fun i => lhs.a i - rhs.a i, lhs.b - rhs.b⟩

/-- `leveled::Add` for two `TRLWE<Torus, N>`: `lhs` copied, then `+= rhs`.
`Poly::operator+=(const Poly&)` adds coefficient by coefficient, as in
`tlweAdd`.

```cpp
TRLWE& operator+=(const TRLWE& other) {
  a_ += other.a_;
  b_ += other.b_;
  return *this;
}
``` -/
def trlweAdd (lhs rhs : Trlwe R N) : Trlwe R N :=
  ⟨fun i => lhs.a i + rhs.a i, fun i => lhs.b i + rhs.b i⟩

/-- `leveled::Sub` for two `TRLWE<Torus, N>`: `lhs` copied, then `-= rhs`, as
in `trlweAdd` with `-` for `+`. -/
def trlweSub (lhs rhs : Trlwe R N) : Trlwe R N :=
  ⟨fun i => lhs.a i - rhs.a i, fun i => lhs.b i - rhs.b i⟩

/-- The `TRLWE<Torus, N>` made from `rotate(trlwe, m)`. `Poly(const Expr&)`
sets coefficient `i` to `0 + expr[i]`, which is `rotate p m i`.

```cpp
return TrlweExpr(rotate(trlwe.a(), m), rotate(trlwe.b(), m));

TRLWE(const TrlweExpr<A, B>& expr) : a_(expr.a()), b_(expr.b()) {}
``` -/
def trlweRotate [NeZero N] (c : Trlwe R N) (m : ℕ) : Trlwe R N :=
  ⟨rotate c.a m, rotate c.b m⟩

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: specification

The objects the results are stated in. Check each against its docstring.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- The phase of a TLWE under the secret `s`: `b - ∑ s_i a_i`. -/
def tlwePhase (s : Fin n → R) (c : Tlwe R n) : R :=
  c.b - ∑ i, s i * c.a i

/-- The phase of a TRLWE under the secret `s`: `b - s * a` in
`R[X] ⧸ (X^N + 1)`. -/
noncomputable def trlwePhase (s : Fin N → R) (c : Trlwe R N) :
    R[X] ⧸ negacyclicIdeal R N :=
  Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly c.b - toPoly s * toPoly c.a)

/-- The ring a TRLWE's phase is in: `ZMod (2^q)[X] / (X^N + 1)`. -/
noncomputable abbrev PhaseRing (q N : ℕ) : Type :=
  (ZMod (2 ^ q))[X] ⧸ negacyclicIdeal (ZMod (2 ^ q)) N

/-- The polynomial of integer coefficients `e`, in `PhaseRing q N`. -/
noncomputable def toPhase {N : ℕ} (q : ℕ) (e : Fin N → ℤ) : PhaseRing q N :=
  Ideal.Quotient.mk _ (toPoly fun j => (e j : ZMod (2 ^ q)))

/-- The TRLWE `c`'s phase under the secret `s` is the message `m` plus the
error `e`. -/
def HasError {q N : ℕ} (s : Fin N → ℤ) (c : Trlwe (ZMod (2 ^ q)) N) (m : PhaseRing q N)
    (e : Fin N → ℤ) : Prop :=
  trlwePhase (fun j => (s j : ZMod (2 ^ q))) c = m + toPhase q e

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

private theorem foldl_sub (f : Fin n → R) (l : List (Fin n)) (x : R) :
    l.foldl (fun pt i => pt - f i) x = x - (l.map f).sum := by
  induction l generalizing x with
  | nil => simp
  | cons i l ih => rw [List.foldl_cons, ih, List.map_cons, List.sum_cons]; ring

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `tlwe::decrypt` returns the phase. -/
theorem tlweDecrypt_eq (s : Fin n → R) (c : Tlwe R n) :
    tlweDecrypt s c = tlwePhase s c := by
  rw [tlweDecrypt, foldl_sub, tlwePhase, Fin.sum_univ_def]

/-- `trlwe::decrypt` returns the phase. -/
theorem trlweDecrypt_spec (s : Fin N → R) (c : Trlwe R N) :
    Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly (trlweDecrypt s c)) =
      trlwePhase s c :=
  schoolbookSubAssign_spec s c.a c.b

/-- `leveled::Add` adds the phases of two TLWEs. -/
theorem tlwePhase_add (s : Fin n → R) (c d : Tlwe R n) :
    tlwePhase s (tlweAdd c d) = tlwePhase s c + tlwePhase s d := by
  simp only [tlwePhase, tlweAdd, mul_add, Finset.sum_add_distrib]
  ring

/-- `leveled::Sub` subtracts the phases of two TLWEs. -/
theorem tlwePhase_sub (s : Fin n → R) (c d : Tlwe R n) :
    tlwePhase s (tlweSub c d) = tlwePhase s c - tlwePhase s d := by
  simp only [tlwePhase, tlweSub, mul_sub, Finset.sum_sub_distrib]
  ring

/-- `leveled::Add` adds the phases of two TRLWEs. -/
theorem trlwePhase_add (s : Fin N → R) (c d : Trlwe R N) :
    trlwePhase s (trlweAdd c d) = trlwePhase s c + trlwePhase s d := by
  simp only [trlwePhase, trlweAdd, toPoly_add', ← map_add]
  congr 1
  ring

/-- `leveled::Sub` subtracts the phases of two TRLWEs. -/
theorem trlwePhase_sub (s : Fin N → R) (c d : Trlwe R N) :
    trlwePhase s (trlweSub c d) = trlwePhase s c - trlwePhase s d := by
  simp only [trlwePhase, trlweSub, toPoly_sub', ← map_sub]
  congr 1
  ring

/-- `rotate` multiplies the phase of a TRLWE by `X^m`. -/
theorem trlwePhase_rotate [NeZero N] (s : Fin N → R) (c : Trlwe R N) (m : ℕ) :
    trlwePhase s (trlweRotate c m) =
      Ideal.Quotient.mk (negacyclicIdeal R N) (X ^ m) * trlwePhase s c := by
  simp only [trlwePhase, trlweRotate, map_sub, map_mul, rotate_spec]
  ring

end Torqus

end
