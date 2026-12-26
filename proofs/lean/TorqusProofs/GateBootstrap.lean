/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.BlindRotate
public import TorqusProofs.ModSwitch
public import TorqusProofs.SampleExtract

/-!
# GateBootstrap

`GateBootstrap::exec_impl(mu, tv, tlwe, bk)` with the test vector
`testvector::generate(c)`: the input's phase, rounded to a multiple of
`1 / (2N)`, decides the output. If it is in `[1/4, 3/4)`, the output's phase is
`mu / 2 + c`, otherwise `mu / 2 - c`, up to `BlindRotate`'s error.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {N l : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare the definitions with `include/tfhe/utility/testvector.hpp` and
`include/tfhe/operation/bootstrap/gate_bootstrap.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `testvector::generate<Torus, N>(c)`: coefficient `i` is `-c` below `N / 2`
and `c` from there.

```cpp
return Poly<Torus, N>([c](uint32_t i) {
  if (i >= (N / 2)) {
    return c;
  } else {
    return -c;
  }
});
``` -/
def testVector {R : Type*} [Neg R] (c : R) : Fin N → R := fun i =>
  if N / 2 ≤ (i : ℕ) then c else -c

/-- `GateBootstrap::exec_impl(mu, tv, tlwe, bk)` with `ExternalProduct` and a
polynomial multiplication `P`, for an input `TLWE<Torus, n>` over
`ModTorus<lweQ, Word>`, `lweWord` the width of `Word`. `amount[i]` is
`mod_switch<M>` of `a()[i]` for `i < n` and of `b()` for `i = n`, with
`M = 2 * N`; `offset` has `a()` 0, as a default `TLWE` does.

```cpp
Vector<ModInt<M>, n + 1> amount;
for (size_t i = 0; i < n; ++i) {
  amount[i] = mod_switch<M>(tlwe.a()[i]);
}
amount[n] = mod_switch<M>(tlwe.b());

TRLWE<rTorus, N> rot =
    BlindRotate<Lwe, Rlwe, Decomp, ExtProd>::exec_impl(tv, amount, bk);

TLWE<rTorus, N> offset;
offset.b() = rTorus(mu.value() / 2);

return leveled::Add<Rlwe>::exec_impl(
    offset, leveled::SampleExtract<Lwe, Rlwe>::exec_impl(rot, 0));
``` -/
def gateBootstrap [NeZero N] {n : ℕ} (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N)
    (word B l lweWord lweQ : ℕ) (mu : ZMod (2 ^ q)) (tv : Trlwe (ZMod (2 ^ q)) N)
    (tlwe : Tlwe (ZMod (2 ^ lweQ)) n) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) :
    Tlwe (ZMod (2 ^ q)) N :=
  let amount : Fin (n + 1) → ℕ := fun i =>
    if h : (i : ℕ) < n then modSwitchTorus lweWord lweQ (2 * N) (tlwe.a ⟨i, h⟩).val
    else modSwitchTorus lweWord lweQ (2 * N) tlwe.b.val
  let rot := blindRotate q P word B l tv amount bk
  tlweAdd ⟨0, ((mu.val / 2 : ℕ) : ZMod (2 ^ q))⟩ (sampleExtract rot 0)

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: the error, written out

Not C++ code: the two errors of `gateBootstrap`, for the variance analysis.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `mod_switch<2N>`'s rounding of the input's phase under the LWE secret `z`,
`2N = 2^m`: the rounding error of `b()` minus `z i` times that of `a()[i]`. -/
def gateBootstrapRound {n : ℕ} (lweWord lweQ m : ℕ) (tlwe : Tlwe (ZMod (2 ^ lweQ)) n)
    (z : Fin n → ℕ) : ℤ :=
  modSwitchTorusRound lweWord lweQ (2 * N) m tlwe.b.val -
    ∑ i, (z i : ℤ) * modSwitchTorusRound lweWord lweQ (2 * N) m (tlwe.a i).val

/-- The error of `gateBootstrap`'s output: coefficient `0` of `blindRotateErr`,
with the `amount` `gateBootstrap` computes and the test vector
`testvector::generate(c)`. -/
def gateBootstrapErr [NeZero N] {n : ℕ} (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N)
    (word B b l lweWord lweQ : ℕ) (s : Fin N → ℤ) (c : ZMod (2 ^ q))
    (tlwe : Tlwe (ZMod (2 ^ lweQ)) n) (z : Fin n → ℕ) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) : ℤ :=
  let amount : Fin (n + 1) → ℕ := fun i =>
    if h : (i : ℕ) < n then modSwitchTorus lweWord lweQ (2 * N) (tlwe.a ⟨i, h⟩).val
    else modSwitchTorus lweWord lweQ (2 * N) tlwe.b.val
  blindRotateErr q P word B b l s ⟨0, testVector c⟩ amount z bk E n ⟨0, NeZero.pos N⟩

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

private theorem rotate_mod [NeZero N] {R : Type*} [CommRing R] (p : Fin N → R) (k : ℕ) :
    rotate p k = rotate p (k % (2 * N)) := by
  funext i
  simp only [rotate, Nat.mod_mod]

private theorem rotate_zero [NeZero N] {R : Type*} [CommRing R] (p : Fin N → R) {k : ℕ}
    (hk : k < 2 * N) :
    rotate p k ⟨0, NeZero.pos N⟩ =
      if ((2 * N - k) % N + k) / N % 2 = 1 then -p ⟨(2 * N - k) % N, Nat.mod_lt _ (NeZero.pos N)⟩
      else p ⟨(2 * N - k) % N, Nat.mod_lt _ (NeZero.pos N)⟩ := by
  simp only [rotate, Nat.mod_eq_of_lt hk, zero_add]

/-- Coefficient `0` of `X^k` times the test vector, for `k < 2N`. -/
private theorem rotate_testVector [NeZero N] {R : Type*} [CommRing R] (hN : 2 ∣ N) (c : R)
    {k : ℕ} (hk : k < 2 * N) :
    rotate (testVector c) k ⟨0, NeZero.pos N⟩ =
      if N / 2 < k ∧ k ≤ 3 * N / 2 then c else -c := by
  have hpos := NeZero.pos N
  have hN2 : 2 ≤ N := by omega
  rw [rotate_zero _ hk]
  rcases (show k = 0 ∨ (0 < k ∧ k < N) ∨ k = N ∨ (N < k ∧ k < 2 * N) by omega) with
    hk0 | ⟨hk1, hk2⟩ | hk0 | ⟨hk1, hk2⟩
  · have hj : (2 * N - k) % N = 0 := by
      rw [hk0, Nat.sub_zero, Nat.mul_mod_left]
    have hd : ¬((2 * N - k) % N + k) / N % 2 = 1 := by
      rw [hj, hk0, Nat.zero_add, Nat.zero_div]
      omega
    rw [ite_eq_right_of_eq_false _ _ (eq_false hd),
      ite_eq_right_of_eq_false _ _ (eq_false (by omega))]
    simp only [testVector, hj]
    rw [ite_eq_right_of_eq_false _ _ (eq_false (by omega))]
  · have hj : (2 * N - k) % N = N - k := by
      rw [Nat.mod_eq_sub_mod (by omega), Nat.mod_eq_of_lt (by omega)]
      omega
    have hd : ((2 * N - k) % N + k) / N % 2 = 1 := by
      rw [hj, show N - k + k = N by omega, Nat.div_self hpos]
    rw [ite_eq_left_of_eq_true _ _ (eq_true hd)]
    simp only [testVector, hj]
    by_cases h1 : N / 2 ≤ N - k
    · rw [ite_eq_left_of_eq_true _ _ (eq_true h1),
      ite_eq_right_of_eq_false _ _ (eq_false (by omega))]
    · rw [ite_eq_right_of_eq_false _ _ (eq_false h1),
      ite_eq_left_of_eq_true _ _ (eq_true (by omega)), neg_neg]
  · have hj : (2 * N - k) % N = 0 := by
      rw [hk0, show 2 * N - N = N by omega, Nat.mod_self]
    have hd : ((2 * N - k) % N + k) / N % 2 = 1 := by
      rw [hj, hk0, Nat.zero_add, Nat.div_self hpos]
    rw [ite_eq_left_of_eq_true _ _ (eq_true hd), ite_eq_left_of_eq_true _ _ (eq_true (by omega))]
    simp only [testVector, hj]
    rw [ite_eq_right_of_eq_false _ _ (eq_false (by omega)), neg_neg]
  · have hj : (2 * N - k) % N = 2 * N - k := Nat.mod_eq_of_lt (by omega)
    have hd : ¬((2 * N - k) % N + k) / N % 2 = 1 := by
      rw [hj, show 2 * N - k + k = 2 * N by omega, Nat.mul_div_cancel _ hpos]
      omega
    rw [ite_eq_right_of_eq_false _ _ (eq_false hd)]
    simp only [testVector, hj]
    by_cases h1 : N / 2 ≤ 2 * N - k
    · rw [ite_eq_left_of_eq_true _ _ (eq_true h1), ite_eq_left_of_eq_true _ _ (eq_true (by omega))]
    · rw [ite_eq_right_of_eq_false _ _ (eq_false h1),
      ite_eq_right_of_eq_false _ _ (eq_false (by omega))]

private theorem modSwitchTorus_lt {word q M v : ℕ} (hM : 0 < M) :
    modSwitchTorus word q M v < M := by
  simp only [modSwitchTorus, modSwitch]
  split_ifs <;> exact Nat.mod_lt _ hM

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `M = 2 * N = 2^m` narrower than the input's Torus,
`2 * |gateBootstrapRound| ≤ (1 + ∑ i, z i) * 2^(lweQ - m)`. -/
theorem abs_gateBootstrapRound_le {n lweWord lweQ m : ℕ} (hM : 2 * N = 2 ^ m)
    (hlq : lweQ ≤ lweWord) (hlw : lweWord ≤ 64) (hmq : m < lweQ)
    (tlwe : Tlwe (ZMod (2 ^ lweQ)) n) (z : Fin n → ℕ) :
    2 * |gateBootstrapRound (N := N) lweWord lweQ m tlwe z| ≤
      (1 + ∑ i, (z i : ℤ)) * 2 ^ (lweQ - m) := by
  have hab := fun v (hv : v < 2 ^ lweQ) =>
    modSwitchTorusRound_abs (word := lweWord) (M := 2 * N) hM hlq hlw hmq hv
  set ea : Fin n → ℤ := fun i => modSwitchTorusRound lweWord lweQ (2 * N) m (tlwe.a i).val
  set eb : ℤ := modSwitchTorusRound lweWord lweQ (2 * N) m tlwe.b.val
  have hea : ∀ i, 2 * |ea i| ≤ 2 ^ (lweQ - m) := fun i => hab _ (ZMod.val_lt _)
  have heb : 2 * |eb| ≤ 2 ^ (lweQ - m) := hab _ (ZMod.val_lt _)
  change 2 * |eb - ∑ i, (z i : ℤ) * ea i| ≤ _
  have h1 : |eb - ∑ i, (z i : ℤ) * ea i| ≤ |eb| + ∑ i, (z i : ℤ) * |ea i| := by
    calc |eb - ∑ i, (z i : ℤ) * ea i| ≤ |eb| + |∑ i, (z i : ℤ) * ea i| := abs_sub _ _
      _ ≤ |eb| + ∑ i, |(z i : ℤ) * ea i| := by
        gcongr
        exact Finset.abs_sum_le_sum_abs _ _
      _ = |eb| + ∑ i, (z i : ℤ) * |ea i| := by simp [abs_mul]
  have h2 : ∑ i, (z i : ℤ) * (2 * |ea i|) ≤ ∑ i, (z i : ℤ) * 2 ^ (lweQ - m) :=
    Finset.sum_le_sum fun i _ => mul_le_mul_of_nonneg_left (hea i) (by positivity)
  have h3 : ∑ i, (z i : ℤ) * (2 * |ea i|) = 2 * ∑ i, (z i : ℤ) * |ea i| := by
    rw [Finset.mul_sum]
    exact Finset.sum_congr rfl fun i _ => by ring
  have h4 : (1 + ∑ i, (z i : ℤ)) * 2 ^ (lweQ - m) =
      2 ^ (lweQ - m) + ∑ i, (z i : ℤ) * 2 ^ (lweQ - m) := by
    rw [add_mul, one_mul, Finset.sum_mul]
  linarith

/-- With `bk` as in `trlwePhase_blindRotate_err`, `M = 2 * N = 2^m` narrower
than the input's Torus (`m < lweQ`) and the test vector
`testvector::generate(c)`, there is a `φ < 2N` with `φ * 2^(lweQ - m)` the
input's phase under the LWE secret `z` plus `gateBootstrapRound`: the phase
rounded to a multiple of `1 / (2N)`. The output's phase under the TRLWE secret
`s` is `mu / 2 + c` if `φ / (2N)` is in `[1/4, 3/4)` and `mu / 2 - c`
otherwise, plus `gateBootstrapErr`. -/
theorem tlwePhase_gateBootstrap_err [NeZero N] {n word q B b lweWord lweQ m : ℕ}
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (s : Fin N → ℤ)
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < lweQ) (mu c : ZMod (2 ^ q))
    (tlwe : Tlwe (ZMod (2 ^ lweQ)) n)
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
    ∃ φ : ℕ, φ < 2 * N ∧
      ((φ * 2 ^ (lweQ - m) : ℕ) : ZMod (2 ^ lweQ)) =
        tlwePhase (fun i => (z i : ZMod (2 ^ lweQ))) tlwe +
          (gateBootstrapRound (N := N) lweWord lweQ m tlwe z : ZMod (2 ^ lweQ)) ∧
      tlwePhase (fun j => (s j : ZMod (2 ^ q)))
          (gateBootstrap q P word B l lweWord lweQ mu ⟨0, testVector c⟩ tlwe bk) =
        ((mu.val / 2 : ℕ) : ZMod (2 ^ q)) +
          (if N / 2 ≤ φ ∧ φ < 3 * N / 2 then c else -c) +
          (gateBootstrapErr q P word B b l lweWord lweQ s c tlwe z bk E : ZMod (2 ^ q)) := by
  have hNpos := NeZero.pos N
  have hN0 : N ≠ 0 := hNpos.ne'
  have h2N : 0 < 2 * N := by omega
  have hNeven : 2 ∣ N := by
    have : 4 ∣ 2 * N := by rw [hM]; exact Nat.pow_dvd_pow 2 hm
    omega
  simp only [gateBootstrap]
  set A : Fin (n + 1) → ℕ := fun i =>
    if h : (i : ℕ) < n then modSwitchTorus lweWord lweQ (2 * N) (tlwe.a ⟨i, h⟩).val
    else modSwitchTorus lweWord lweQ (2 * N) tlwe.b.val with hAdef
  have hAlast : A (Fin.last n) = modSwitchTorus lweWord lweQ (2 * N) tlwe.b.val := by
    simp [hAdef]
  have hAcs : ∀ i : Fin n, A i.castSucc = modSwitchTorus lweWord lweQ (2 * N) (tlwe.a i).val := by
    intro i
    simp [hAdef]
  have hAlt : A (Fin.last n) < 2 * N := by
    rw [hAlast]
    exact modSwitchTorus_lt h2N
  set ea : Fin n → ℤ := fun i => modSwitchTorusRound lweWord lweQ (2 * N) m (tlwe.a i).val
  set eb : ℤ := modSwitchTorusRound lweWord lweQ (2 * N) m tlwe.b.val
  have hcA : ∀ i, (modSwitchTorus lweWord lweQ (2 * N) (tlwe.a i).val : ℤ) * 2 ^ (lweQ - m) ≡
      (tlwe.a i).val + ea i [ZMOD 2 ^ lweQ] := fun i => modSwitchTorusRound_spec _ _ _ _ _
  have hcB : (modSwitchTorus lweWord lweQ (2 * N) tlwe.b.val : ℤ) * 2 ^ (lweQ - m) ≡
      tlwe.b.val + eb [ZMOD 2 ^ lweQ] := modSwitchTorusRound_spec _ _ _ _ _
  set S : ℤ := ∑ i : Fin n, (A i.castSucc : ℤ) * z i with hS
  set φz : ℤ := ((A (Fin.last n) : ℤ) - S) % (2 * N) with hφz
  have hφ0 : 0 ≤ φz := Int.emod_nonneg _ (by omega)
  have hφlt : φz < 2 * N := Int.emod_lt_of_pos _ (by omega)
  refine ⟨φz.toNat, by omega, ?_, ?_⟩
  · -- `φ * 2^(lweQ - m)` is the phase plus the rounding error.
    have hcast : ∀ {x y : ℤ}, x ≡ y [ZMOD 2 ^ lweQ] → (x : ZMod (2 ^ lweQ)) = y := by
      intro x y h
      exact (ZMod.intCast_eq_intCast_iff' x y (2 ^ lweQ)).2 (by exact_mod_cast h)
    have hB' := hcast hcB
    have hA' := fun i => hcast (hcA i)
    have hq0 : (((2 * N : ℤ) * 2 ^ (lweQ - m) : ℤ) : ZMod (2 ^ lweQ)) = 0 := by
      have : (2 * N : ℤ) * 2 ^ (lweQ - m) = ((2 ^ lweQ : ℕ) : ℤ) := by
        rw [show (2 * N : ℤ) = ((2 * N : ℕ) : ℤ) by push_cast; ring, hM]
        push_cast
        rw [← pow_add, Nat.add_sub_cancel' hmq.le]
      rw [this, Int.cast_natCast, ZMod.natCast_self]
    have hsum : ((S * 2 ^ (lweQ - m) : ℤ) : ZMod (2 ^ lweQ)) =
        ∑ i, (z i : ZMod (2 ^ lweQ)) * tlwe.a i +
          ((∑ i, (z i : ℤ) * ea i : ℤ) : ZMod (2 ^ lweQ)) := by
      rw [hS, Finset.sum_mul]
      push_cast
      rw [← Finset.sum_add_distrib]
      refine Finset.sum_congr rfl fun i _ => ?_
      have := hA' i
      rw [← hAcs i] at this
      push_cast at this
      rw [← ZMod.natCast_zmod_val (tlwe.a i)]
      linear_combination (z i : ZMod (2 ^ lweQ)) * this
    rw [← Int.cast_natCast]
    push_cast [Int.toNat_of_nonneg hφ0]
    rw [hφz, Int.emod_def]
    simp only [tlwePhase]
    rw [← hAlast] at hB'
    push_cast at hB' hsum hq0 ⊢
    rw [ZMod.natCast_zmod_val] at hB'
    simp only [gateBootstrapRound]
    push_cast
    linear_combination hB' - hsum - (((A (Fin.last n) : ℤ) - S) / (2 * N) : ℤ) * hq0
  · -- The output.
    have heq := trlwePhase_blindRotate_err hB hb hl hq P hP s
      (⟨0, testVector c⟩ : Trlwe (ZMod (2 ^ q)) N) A z hz bk E hA hR
    set err := blindRotateErr q P word B b l s ⟨0, testVector c⟩ A z bk E n
    have herr : gateBootstrapErr q P word B b l lweWord lweQ s c tlwe z bk E = err ⟨0, hNpos⟩ :=
      rfl
    rw [herr]
    set k := (2 * N - A (Fin.last n)) % (2 * N) + ∑ i : Fin n, A i.castSucc * z i with hk
    have htv : trlwePhase (fun j => (s j : ZMod (2 ^ q))) ⟨0, testVector c⟩ =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N) (toPoly (testVector (N := N) c)) := by
      have : toPoly (0 : Fin N → ZMod (2 ^ q)) = 0 := by simp [toPoly]
      simp only [trlwePhase, this, mul_zero, sub_zero]
    have hrot : trlwePhase (fun j => (s j : ZMod (2 ^ q)))
        (blindRotate q P word B l ⟨0, testVector c⟩ A bk) =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (toPoly (rotate (testVector c) k + fun j => (err j : ZMod (2 ^ q)))) := by
      rw [heq, htv, ← map_mul, ← rotate_spec, toPoly_add, map_add]
    have hext := tlwePhase_sampleExtract _ _ 0 _ hrot
    have h0 : (0 : Fin N) = ⟨0, hNpos⟩ := Fin.ext (by simp)
    rw [toPoly_modByMonic hN0, coeff_toPoly] at hext
    have hoff : tlwePhase (fun j => (s j : ZMod (2 ^ q)))
        (⟨0, ((mu.val / 2 : ℕ) : ZMod (2 ^ q))⟩ : Tlwe (ZMod (2 ^ q)) N) =
        ((mu.val / 2 : ℕ) : ZMod (2 ^ q)) := by
      simp [tlwePhase]
    -- `k` is `-φ` modulo `2N`.
    have hkmod : (k : ℤ) ≡ 2 * N - φz [ZMOD 2 * N] := by
      have hk' : (k : ℤ) = ((2 * N : ℤ) - A (Fin.last n)) % (2 * N) + S := by
        rw [hk, hS]
        push_cast [Nat.cast_sub hAlt.le]
        rfl
      calc (k : ℤ) = ((2 * N : ℤ) - A (Fin.last n)) % (2 * N) + S := hk'
        _ ≡ ((2 * N : ℤ) - A (Fin.last n)) + S [ZMOD 2 * N] := (Int.mod_modEq _ _).add_right _
        _ = 2 * N - ((A (Fin.last n) : ℤ) - S) := by ring
        _ ≡ 2 * N - φz [ZMOD 2 * N] := (Int.mod_modEq _ _).symm.sub_left _
    have hkmod' : k % (2 * N) = (2 * N - φz.toNat) % (2 * N) := by
      have : ((k % (2 * N) : ℕ) : ℤ) = (((2 * N - φz.toNat) % (2 * N) : ℕ) : ℤ) := by
        push_cast [Nat.cast_sub (show φz.toNat ≤ 2 * N by omega), Int.toNat_of_nonneg hφ0]
        exact hkmod
      exact_mod_cast this
    have hsel : (N / 2 < k % (2 * N) ∧ k % (2 * N) ≤ 3 * N / 2) =
        (N / 2 ≤ φz.toNat ∧ φz.toNat < 3 * N / 2) := by
      rw [hkmod']
      apply propext
      rcases Nat.eq_zero_or_pos φz.toNat with h0 | h0
      · rw [h0, Nat.sub_zero, Nat.mod_self]
        omega
      · rw [Nat.mod_eq_of_lt (by omega)]
        omega
    rw [tlwePhase_add, hoff, hext, Pi.add_apply, h0, rotate_mod,
      rotate_testVector hNeven c (Nat.mod_lt _ h2N)]
    simp only [hsel]
    ring


/-- With `bk` as in `trlwePhase_blindRotate`, `M = 2 * N = 2^m` narrower than
the input's Torus (`m < lweQ`) and the test vector `testvector::generate(c)`,
there is a `φ < 2N`, the input's phase under the LWE secret `z` rounded to a
multiple of `1 / (2N)`: `φ * 2^(lweQ - m)` is the phase plus an `e` with
`2 * |e| ≤ (1 + ∑ i, z i) * 2^(lweQ - m)`. The output's phase under the TRLWE
secret `s` is `mu / 2 + c` if `φ / (2N)` is in `[1/4, 3/4)` and `mu / 2 - c`
otherwise, plus an integer error `err` with
`|err| ≤ n * 2 * l * N * (B / 2) * β + (∑ i, z i) * (1 + N) * (2^(q - b * l) / 2)`. -/
theorem tlwePhase_gateBootstrap [NeZero N] {n word q B b β lweWord lweQ m : ℕ}
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1)
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < lweQ) (hlq : lweQ ≤ lweWord)
    (hlw : lweWord ≤ 64) (mu c : ZMod (2 ^ q)) (tlwe : Tlwe (ZMod (2 ^ lweQ)) n)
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
    ∃ φ : ℕ, φ < 2 * N ∧
      (∃ e : ℤ, 2 * |e| ≤ (1 + ∑ i, (z i : ℤ)) * 2 ^ (lweQ - m) ∧
        ((φ * 2 ^ (lweQ - m) : ℕ) : ZMod (2 ^ lweQ)) =
          tlwePhase (fun i => (z i : ZMod (2 ^ lweQ))) tlwe + (e : ZMod (2 ^ lweQ))) ∧
      ∃ err : ℤ,
        |err| ≤ n * (2 * l * N * ((B / 2 : ℕ) : ℤ) * β) +
          (∑ i, (z i : ℤ)) * (1 + N) * ((2 ^ (q - b * l) / 2 : ℕ) : ℤ) ∧
        tlwePhase (fun j => (s j : ZMod (2 ^ q)))
            (gateBootstrap q P word B l lweWord lweQ mu ⟨0, testVector c⟩ tlwe bk) =
          ((mu.val / 2 : ℕ) : ZMod (2 ^ q)) +
            (if N / 2 ≤ φ ∧ φ < 3 * N / 2 then c else -c) + (err : ZMod (2 ^ q)) := by
  obtain ⟨φ, hφ, hround, hout⟩ := tlwePhase_gateBootstrap_err hB hb hl hq P hP s hM hm hmq mu c
    tlwe z hz bk E hA hR
  refine ⟨φ, hφ, ⟨gateBootstrapRound (N := N) lweWord lweQ m tlwe z, ?_, hround⟩,
    gateBootstrapErr q P word B b l lweWord lweQ s c tlwe z bk E,
    abs_blindRotateErr_le hB hb hl hq P s hs _ _ z bk E hE _, hout⟩
  exact abs_gateBootstrapRound_le hM hlq hlw hmq tlwe z

end Torqus

end
