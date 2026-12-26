/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.CMux

/-!
# BlindRotate

`BlindRotate::exec_impl`: with `bk i` a TRGSW of the LWE secret's coefficient
`z i`, `0` or `1`, the phase of the output is
`X^(-b + ∑ i, a_i * z i)` times the phase of `tv`, plus an error of at most
`n * 2 * l * N * (B / 2) * β + (∑ i, z i) * (1 + N) * ε` in each coefficient,
the errors of the `n` CMuxes in `CMux.lean` added up.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {N l : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare the definitions with `include/tfhe/operation/bootstrap/blindrotate.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `acc` after the first `k` rounds of the loop in
`BlindRotate::exec_impl(tv, amount, bk)`, with `ExternalProduct` and a
polynomial multiplication `P`. `amount i` is `amount[i].value()`, below
`M = 2 * N`, so the cast to `uint32_t` keeps it; `(-b).value()`, negated in
`ModInt<M>`, is `(M - b) % M`. Round `i` replaces `acc` with `CMux` of `acc`
and `rotate(acc, a_i)`, which `TRLWE(const TrlweExpr&)` evaluates as
`trlweRotate`.

```cpp
ModInt<M> b = amount[n];
uint32_t neg_b = static_cast<uint32_t>((-b).value());
TRLWE<Torus, N> acc = rotate(tv, neg_b);

for (size_t i = 0; i < n; ++i) {
  ModInt<M> ai = amount[i];
  uint32_t ai_amount = static_cast<uint32_t>(ai.value());
  acc = CMux<Rlwe, Decomp, ExtProd>::exec_impl(
      bk[i], acc, TRLWE<Torus, N>(rotate(acc, ai_amount)));
}
``` -/
def blindRotateAcc [NeZero N] {n : ℕ} (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N) (word B l : ℕ)
    (tv : Trlwe (ZMod (2 ^ q)) N) (amount : Fin (n + 1) → ℕ)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) : ℕ → Trlwe (ZMod (2 ^ q)) N
  | 0 => trlweRotate tv ((2 * N - amount (Fin.last n)) % (2 * N))
  | k + 1 =>
    let acc := blindRotateAcc q P word B l tv amount bk k
    if h : k < n then
      cmux q P word B l (bk ⟨k, h⟩) acc (trlweRotate acc (amount ⟨k, by omega⟩))
    else acc

/-- `BlindRotate::exec_impl(tv, amount, bk)`: `acc` after all `n` rounds.

```cpp
return acc;
``` -/
def blindRotate [NeZero N] {n : ℕ} (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N) (word B l : ℕ)
    (tv : Trlwe (ZMod (2 ^ q)) N) (amount : Fin (n + 1) → ℕ)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) : Trlwe (ZMod (2 ^ q)) N :=
  blindRotateAcc q P word B l tv amount bk n

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

private theorem rotate_intCast [NeZero N] {q : ℕ} (e : Fin N → ℤ) (m : ℕ) :
    (fun j => ((rotate e m j : ℤ) : ZMod (2 ^ q))) =
      rotate (fun j => (e j : ZMod (2 ^ q))) m := by
  funext j
  simp only [rotate]
  split_ifs <;> simp

private theorem abs_rotate_le [NeZero N] (e : Fin N → ℤ) (m : ℕ) (c : ℤ)
    (h : ∀ j, |e j| ≤ c) (j : Fin N) : |rotate e m j| ≤ c := by
  simp only [rotate]
  split_ifs <;> simp [abs_neg, h]

/-- Multiplying an integer error by `X^m` gives an integer error of the same
size. -/
private theorem mk_X_pow_mul_err [NeZero N] {q : ℕ} (e : Fin N → ℤ) (m : ℕ) :
    Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N) (X ^ m) *
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (toPoly (fun j => (e j : ZMod (2 ^ q)))) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j => ((rotate e m j : ℤ) : ZMod (2 ^ q)))) := by
  rw [rotate_intCast, rotate_spec, map_mul]

/-- `z` and `amount` on `ℕ`, `0` past `n`, for sums over the first `k` rounds. -/
private def roundBit {n : ℕ} (z : Fin n → ℕ) (i : ℕ) : ℕ :=
  if h : i < n then z ⟨i, h⟩ else 0

private def roundAmount {n : ℕ} (amount : Fin (n + 1) → ℕ) (i : ℕ) : ℕ :=
  if h : i < n then amount ⟨i, by omega⟩ else 0

/-- The phase of `acc` after `k` rounds. -/
private theorem trlwePhase_blindRotateAcc [NeZero N] {n word q B b β : ℕ} (hB : B = 2 ^ b)
    (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
    (hP : P.Sums (2 * l) (B / 2)) (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1)
    (tv : Trlwe (ZMod (2 ^ q)) N) (amount : Fin (n + 1) → ℕ)
    (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) (hE : ∀ i r j, |E i r j| ≤ β)
    (hA : ∀ (i : Fin n) (r : Fin l),
      trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk i (Trgsw.rowA r)) =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (toPoly (fun j => (E i (Trgsw.rowA r) j : ZMod (2 ^ q))) -
            C ((z i * 2 ^ (q - b * (r + 1)) : ℕ) : ZMod (2 ^ q)) *
              toPoly (fun j => (s j : ZMod (2 ^ q)))))
    (hR : ∀ (i : Fin n) (r : Fin l),
      trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk i (Trgsw.rowB r)) =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (toPoly (fun j => (E i (Trgsw.rowB r) j : ZMod (2 ^ q))) +
            C ((z i * 2 ^ (q - b * (r + 1)) : ℕ) : ZMod (2 ^ q))))
    (k : ℕ) (hk : k ≤ n) :
    ∃ err : Fin N → ℤ,
      (∀ j, |err j| ≤ k * (2 * l * N * ((B / 2 : ℕ) : ℤ) * β) +
        (∑ i ∈ Finset.range k, (roundBit z i : ℤ)) * (1 + N) *
          ((2 ^ (q - b * l) / 2 : ℕ) : ℤ)) ∧
      trlwePhase (fun j => (s j : ZMod (2 ^ q))) (blindRotateAcc q P word B l tv amount bk k) =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
            (X ^ ((2 * N - amount (Fin.last n)) % (2 * N) +
              ∑ i ∈ Finset.range k, roundAmount amount i * roundBit z i)) *
          trlwePhase (fun j => (s j : ZMod (2 ^ q))) tv +
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (toPoly (fun j => (err j : ZMod (2 ^ q)))) := by
  induction k with
  | zero =>
    refine ⟨0, fun j => by simp, ?_⟩
    simp only [blindRotateAcc, trlwePhase_rotate, Finset.range_zero, Finset.sum_empty,
      add_zero, Pi.zero_apply, Int.cast_zero]
    have : toPoly (fun _ : Fin N => (0 : ZMod (2 ^ q))) = 0 := by
      simp [toPoly]
    rw [this, map_zero, add_zero]
  | succ k ih =>
    have hkn : k < n := by omega
    obtain ⟨err, hbound, heq⟩ := ih (by omega)
    set acc := blindRotateAcc q P word B l tv amount bk k with hacc
    set a := amount ⟨k, by omega⟩
    obtain ⟨errk, hboundk, heqk⟩ := trlwePhase_cmux hB hb hl hq (hz ⟨k, hkn⟩) P hP s hs
      (bk ⟨k, hkn⟩) acc (trlweRotate acc a) (E ⟨k, hkn⟩) (hE _) (hA _) (hR _)
    have hsel : trlwePhase (fun j => (s j : ZMod (2 ^ q)))
        (if z ⟨k, hkn⟩ = 0 then acc else trlweRotate acc a) =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N) (X ^ (a * z ⟨k, hkn⟩)) *
          trlwePhase (fun j => (s j : ZMod (2 ^ q))) acc := by
      have := hz ⟨k, hkn⟩
      interval_cases h : z ⟨k, hkn⟩
      · simp
      · simp [trlwePhase_rotate]
    refine ⟨fun j => rotate err (a * z ⟨k, hkn⟩) j + errk j, fun j => ?_, ?_⟩
    · have h1 := abs_rotate_le err (a * z ⟨k, hkn⟩) _ hbound j
      have h2 := hboundk j
      have hbit : roundBit z k = z ⟨k, hkn⟩ := by simp [roundBit, hkn]
      rw [Finset.sum_range_succ, hbit]
      push_cast
      calc |rotate err (a * z ⟨k, hkn⟩) j + errk j|
          ≤ |rotate err (a * z ⟨k, hkn⟩) j| + |errk j| := abs_add_le _ _
        _ ≤ _ := by push_cast at h1 h2; linarith
    · have hbit : roundBit z k = z ⟨k, hkn⟩ := by simp [roundBit, hkn]
      have hamt : roundAmount amount k = a := by simp [roundAmount, hkn, a]
      simp only [blindRotateAcc, hkn, ↓reduceDIte]
      rw [← hacc, heqk, hsel, heq, Finset.sum_range_succ, hbit, hamt]
      have hsum : (fun j => ((rotate err (a * z ⟨k, hkn⟩) j + errk j : ℤ) : ZMod (2 ^ q))) =
          (fun j => ((rotate err (a * z ⟨k, hkn⟩) j : ℤ) : ZMod (2 ^ q))) +
            fun j => ((errk j : ℤ) : ZMod (2 ^ q)) := by
        funext j
        simp
      rw [hsum, toPoly_add, map_add, ← mk_X_pow_mul_err]
      simp only [pow_add, map_mul]
      ring

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- With `bk i` a TRGSW of `z i ≤ 1` as in `trlwePhase_cmux`, its rows' noise
`E i` at most `β`, the phase of `BlindRotate` is
`X^((2N - b) % 2N + ∑ i, a_i * z i)` times the phase of `tv`, `b` and `a_i`
the entries of `amount`, plus an integer error `err` with
`|err j| ≤ n * 2 * l * N * (B / 2) * β + (∑ i, z i) * (1 + N) * (2^(q - b * l) / 2)`.
`X^(2N) = 1`, so the power is `X^(-b + ∑ i, a_i * z i)`. -/
theorem trlwePhase_blindRotate [NeZero N] {n word q B b β : ℕ} (hB : B = 2 ^ b)
    (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
    (hP : P.Sums (2 * l) (B / 2)) (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1)
    (tv : Trlwe (ZMod (2 ^ q)) N) (amount : Fin (n + 1) → ℕ)
    (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) (hE : ∀ i r j, |E i r j| ≤ β)
    (hA : ∀ (i : Fin n) (r : Fin l),
      trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk i (Trgsw.rowA r)) =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (toPoly (fun j => (E i (Trgsw.rowA r) j : ZMod (2 ^ q))) -
            C ((z i * 2 ^ (q - b * (r + 1)) : ℕ) : ZMod (2 ^ q)) *
              toPoly (fun j => (s j : ZMod (2 ^ q)))))
    (hR : ∀ (i : Fin n) (r : Fin l),
      trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk i (Trgsw.rowB r)) =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (toPoly (fun j => (E i (Trgsw.rowB r) j : ZMod (2 ^ q))) +
            C ((z i * 2 ^ (q - b * (r + 1)) : ℕ) : ZMod (2 ^ q)))) :
    ∃ err : Fin N → ℤ,
      (∀ j, |err j| ≤ n * (2 * l * N * ((B / 2 : ℕ) : ℤ) * β) +
        (∑ i, (z i : ℤ)) * (1 + N) * ((2 ^ (q - b * l) / 2 : ℕ) : ℤ)) ∧
      trlwePhase (fun j => (s j : ZMod (2 ^ q))) (blindRotate q P word B l tv amount bk) =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
            (X ^ ((2 * N - amount (Fin.last n)) % (2 * N) +
              ∑ i : Fin n, amount i.castSucc * z i)) *
          trlwePhase (fun j => (s j : ZMod (2 ^ q))) tv +
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (toPoly (fun j => (err j : ZMod (2 ^ q)))) := by
  obtain ⟨err, hbound, heq⟩ := trlwePhase_blindRotateAcc hB hb hl hq P hP s hs tv amount z hz
    bk E hE hA hR n le_rfl
  have hbits : ∑ i ∈ Finset.range n, (roundBit z i : ℤ) = ∑ i, (z i : ℤ) := by
    rw [Finset.sum_range (fun i => (roundBit z i : ℤ))]
    simp [roundBit]
  have hexp : ∑ i ∈ Finset.range n, roundAmount amount i * roundBit z i =
      ∑ i : Fin n, amount i.castSucc * z i := by
    rw [Finset.sum_range (fun i => roundAmount amount i * roundBit z i)]
    simp only [roundAmount, roundBit, Fin.is_lt, ↓reduceDIte]
    rfl
  refine ⟨err, fun j => ?_, ?_⟩
  · rw [← hbits]
    exact hbound j
  · rw [blindRotate, heq, hexp]

end Torqus

end
