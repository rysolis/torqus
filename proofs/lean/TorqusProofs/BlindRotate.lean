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
## REVIEW: the error, written out

Not C++ code: the error of `acc`, round by round, for the variance analysis.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- The error of `acc` after the first `k` rounds of `blindRotateAcc`, with
`bk i` a TRGSW of `z i` whose rows' noise is `E i`. Round `i` rotates the
error so far by `a_i * z i`, as it rotates the phase, and adds the CMux's
error: `extProdNoise + z i * extProdRound` on `rotate(acc, a_i) - acc`. -/
def blindRotateErr [NeZero N] {n : ℕ} (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N) (word B b l : ℕ)
    (s : Fin N → ℤ) (tv : Trlwe (ZMod (2 ^ q)) N) (amount : Fin (n + 1) → ℕ)
    (z : Fin n → ℕ) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) : ℕ → Fin N → ℤ
  | 0 => 0
  | k + 1 =>
    if h : k < n then
      let acc := blindRotateAcc q P word B l tv amount bk k
      let a := amount ⟨k, by omega⟩
      let d := trlweSub (trlweRotate acc a) acc
      fun j => rotate (blindRotateErr q P word B b l s tv amount z bk E k) (a * z ⟨k, h⟩) j +
        extProdNoise word q B l d (E ⟨k, h⟩) j + z ⟨k, h⟩ * extProdRound word q B b l s d j
    else blindRotateErr q P word B b l s tv amount z bk E k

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

/-- The phase of `acc` after `k` rounds, with the error written out. -/
private theorem trlwePhase_blindRotateAcc_err [NeZero N] {n word q B b : ℕ} (hB : B = 2 ^ b)
    (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
    (hP : P.Sums (2 * l) (B / 2)) (s : Fin N → ℤ)
    (tv : Trlwe (ZMod (2 ^ q)) N) (amount : Fin (n + 1) → ℕ)
    (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ)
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
    trlwePhase (fun j => (s j : ZMod (2 ^ q))) (blindRotateAcc q P word B l tv amount bk k) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (X ^ ((2 * N - amount (Fin.last n)) % (2 * N) +
            ∑ i ∈ Finset.range k, roundAmount amount i * roundBit z i)) *
        trlwePhase (fun j => (s j : ZMod (2 ^ q))) tv +
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j =>
          (blindRotateErr q P word B b l s tv amount z bk E k j : ZMod (2 ^ q)))) := by
  induction k with
  | zero =>
    simp only [blindRotateAcc, blindRotateErr, trlwePhase_rotate, Finset.range_zero,
      Finset.sum_empty, add_zero, Pi.zero_apply, Int.cast_zero]
    have : toPoly (fun _ : Fin N => (0 : ZMod (2 ^ q))) = 0 := by
      simp [toPoly]
    rw [this, map_zero, add_zero]
  | succ k ih =>
    have hkn : k < n := by omega
    have heq := ih (by omega)
    set acc := blindRotateAcc q P word B l tv amount bk k with hacc
    set a := amount ⟨k, by omega⟩
    have heqk := trlwePhase_cmux_err hB hb hl hq (hz ⟨k, hkn⟩) P hP s
      (bk ⟨k, hkn⟩) acc (trlweRotate acc a) (E ⟨k, hkn⟩) (hA _) (hR _)
    have hsel : trlwePhase (fun j => (s j : ZMod (2 ^ q)))
        (if z ⟨k, hkn⟩ = 0 then acc else trlweRotate acc a) =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N) (X ^ (a * z ⟨k, hkn⟩)) *
          trlwePhase (fun j => (s j : ZMod (2 ^ q))) acc := by
      have := hz ⟨k, hkn⟩
      interval_cases h : z ⟨k, hkn⟩
      · simp
      · simp [trlwePhase_rotate]
    have hbit : roundBit z k = z ⟨k, hkn⟩ := by simp [roundBit, hkn]
    have hamt : roundAmount amount k = a := by simp [roundAmount, hkn, a]
    simp only [blindRotateAcc, blindRotateErr, hkn, ↓reduceDIte]
    rw [← hacc, heqk, hsel, heq, Finset.sum_range_succ, hbit, hamt]
    set e := blindRotateErr q P word B b l s tv amount z bk E k
    set f : Fin N → ℤ := fun j => extProdNoise word q B l (trlweSub (trlweRotate acc a) acc)
      (E ⟨k, hkn⟩) j + z ⟨k, hkn⟩ * extProdRound word q B b l s (trlweSub (trlweRotate acc a) acc) j
    have hsum : (fun j => ((rotate e (a * z ⟨k, hkn⟩) j +
        extProdNoise word q B l (trlweSub (trlweRotate acc a) acc) (E ⟨k, hkn⟩) j +
        z ⟨k, hkn⟩ * extProdRound word q B b l s (trlweSub (trlweRotate acc a) acc) j : ℤ) :
          ZMod (2 ^ q))) =
        (fun j => ((rotate e (a * z ⟨k, hkn⟩) j : ℤ) : ZMod (2 ^ q))) +
          fun j => ((f j : ℤ) : ZMod (2 ^ q)) := by
      funext j
      simp only [f, Pi.add_apply]
      push_cast
      ring
    rw [hsum, toPoly_add, map_add, ← mk_X_pow_mul_err]
    simp only [f, pow_add, map_mul]
    ring

/-- `blindRotateErr` after `k` rounds, bounded round by round. -/
private theorem abs_blindRotateErr_le_aux [NeZero N] {n word q B b β : ℕ} (hB : B = 2 ^ b)
    (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
    (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1) (tv : Trlwe (ZMod (2 ^ q)) N)
    (amount : Fin (n + 1) → ℕ) (z : Fin n → ℕ) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) (hE : ∀ i r j, |E i r j| ≤ β) (k : ℕ) (hk : k ≤ n)
    (j : Fin N) :
    |blindRotateErr q P word B b l s tv amount z bk E k j| ≤
      k * (2 * l * N * ((B / 2 : ℕ) : ℤ) * β) +
        (∑ i ∈ Finset.range k, (roundBit z i : ℤ)) * (1 + N) *
          ((2 ^ (q - b * l) / 2 : ℕ) : ℤ) := by
  induction k generalizing j with
  | zero => simp [blindRotateErr]
  | succ k ih =>
    have hkn : k < n := by omega
    have hbit : roundBit z k = z ⟨k, hkn⟩ := by simp [roundBit, hkn]
    simp only [blindRotateErr, hkn, ↓reduceDIte]
    set d := trlweSub (trlweRotate (blindRotateAcc q P word B l tv amount bk k)
      (amount ⟨k, by omega⟩)) (blindRotateAcc q P word B l tv amount bk k)
    have h1 := abs_rotate_le _ (amount ⟨k, by omega⟩ * z ⟨k, hkn⟩) _ (ih (by omega)) j
    have h2 := abs_extProdNoise_le hB hb hl hq d (E ⟨k, hkn⟩) (hE _) j
    have h3 := abs_extProdRound_le hB hb hl hq s hs d j
    have h4 : |(z ⟨k, hkn⟩ : ℤ) * extProdRound word q B b l s d j| ≤
        (z ⟨k, hkn⟩ : ℤ) * ((1 + N) * ((2 ^ (q - b * l) / 2 : ℕ) : ℤ)) := by
      rw [abs_mul, Nat.abs_cast]
      exact mul_le_mul_of_nonneg_left h3 (Nat.cast_nonneg _)
    rw [Finset.sum_range_succ, hbit, Nat.cast_succ]
    set x := rotate (blindRotateErr q P word B b l s tv amount z bk E k)
      (amount ⟨k, by omega⟩ * z ⟨k, hkn⟩) j
    set y := extProdNoise word q B l d (E ⟨k, hkn⟩) j
    set w := (z ⟨k, hkn⟩ : ℤ) * extProdRound word q B b l s d j
    have h5 : |x + y + w| ≤ |x| + |y| + |w| :=
      (abs_add_le _ _).trans (by linarith [abs_add_le x y])
    linarith

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- With `bk i` a TRGSW of `z i ≤ 1` as in `trlwePhase_cmux_err`, its rows'
noise `E i`, the phase of `BlindRotate` is
`X^((2N - b) % 2N + ∑ i, a_i * z i)` times the phase of `tv` plus
`blindRotateErr` after all `n` rounds. -/
theorem trlwePhase_blindRotate_err [NeZero N] {n word q B b : ℕ} (hB : B = 2 ^ b)
    (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
    (hP : P.Sums (2 * l) (B / 2)) (s : Fin N → ℤ)
    (tv : Trlwe (ZMod (2 ^ q)) N) (amount : Fin (n + 1) → ℕ)
    (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ)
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
    trlwePhase (fun j => (s j : ZMod (2 ^ q))) (blindRotate q P word B l tv amount bk) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (X ^ ((2 * N - amount (Fin.last n)) % (2 * N) +
            ∑ i : Fin n, amount i.castSucc * z i)) *
        trlwePhase (fun j => (s j : ZMod (2 ^ q))) tv +
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j =>
          (blindRotateErr q P word B b l s tv amount z bk E n j : ZMod (2 ^ q)))) := by
  have hexp : ∑ i ∈ Finset.range n, roundAmount amount i * roundBit z i =
      ∑ i : Fin n, amount i.castSucc * z i := by
    rw [Finset.sum_range (fun i => roundAmount amount i * roundBit z i)]
    simp only [roundAmount, roundBit, Fin.is_lt, ↓reduceDIte]
    rfl
  rw [blindRotate, trlwePhase_blindRotateAcc_err hB hb hl hq P hP s tv amount z hz bk E hA hR n
    le_rfl, hexp]

/-- With `bk i`'s rows' noise at most `β` and a secret `s` with coefficients in
`[-1, 1]`, `|blindRotateErr j| ≤ n * 2 * l * N * (B / 2) * β +
(∑ i, z i) * (1 + N) * (2^(q - b * l) / 2)` after all `n` rounds. -/
theorem abs_blindRotateErr_le [NeZero N] {n word q B b β : ℕ} (hB : B = 2 ^ b)
    (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
    (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1) (tv : Trlwe (ZMod (2 ^ q)) N)
    (amount : Fin (n + 1) → ℕ) (z : Fin n → ℕ) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) (hE : ∀ i r j, |E i r j| ≤ β) (j : Fin N) :
    |blindRotateErr q P word B b l s tv amount z bk E n j| ≤
      n * (2 * l * N * ((B / 2 : ℕ) : ℤ) * β) +
        (∑ i, (z i : ℤ)) * (1 + N) * ((2 ^ (q - b * l) / 2 : ℕ) : ℤ) := by
  have hbits : ∑ i ∈ Finset.range n, (roundBit z i : ℤ) = ∑ i, (z i : ℤ) := by
    rw [Finset.sum_range (fun i => (roundBit z i : ℤ))]
    simp [roundBit]
  rw [← hbits]
  exact abs_blindRotateErr_le_aux hB hb hl hq P s hs tv amount z bk E hE n le_rfl j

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
  exact ⟨blindRotateErr q P word B b l s tv amount z bk E n,
    abs_blindRotateErr_le hB hb hl hq P s hs tv amount z bk E hE,
    trlwePhase_blindRotate_err hB hb hl hq P hP s tv amount z hz bk E hA hR⟩

end Torqus

end
