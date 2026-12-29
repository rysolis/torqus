/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Bootstrap.GateBootstrap
public import TorqusProofs.Leveled.KeySwitch
public import TorqusProofs.Gate.Dial

/-!
# Gates

`HomAnd`, `HomOr`, `HomAndNot` and `HomXor`, each run as its `exec` runs it:
combine the inputs, `GateBootstrap`, then `key_switch`. A bit `x` is the torus
point `x / 4`, tick `x` of a `Dial<4>`. If the inputs' errors and the rounding
to multiples of `1 / (2N)` stay within the margin, the output's phase is the
gate's bit `/ 4` plus the errors of `BlindRotate` and `KeySwitch`;
`Gate/Dial.lean` reads that as the bit while that error is below `1 / 8`.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {N l n : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare the definitions with `include/torqus/gate/hom_and.hpp`, `hom_or.hpp`,
`hom_and_not.hpp` and `hom_xor.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- What each gate does after combining its inputs into `combined`: the
bootstrap with `mu = 1/4` and the test vector `testvector::generate(mu / 2)`,
then `key_switch` (`KeySwitch<ExtractedLwe<Rlwe>, Lwe, Kst>::exec_impl`) with the
key-switching key `ksk`. The gates' `Torus` and `rTorus` are one type
`ModTorus<q, Word>`, `word` the width of `Word`, as `GateBootstrap::exec_impl`
takes the gate's `mu` as an `rTorus`.

```cpp
static constexpr Torus mu(1u, 4u);
TRLWE<rTorus, N> tv;
tv.b() = testvector::generate<rTorus, N>(rTorus(mu.value() >> 1u));
...
Backend<Lwe, Rlwe, Decomp>::exec_impl(mu, tv, combined, bk)
```

```cpp
return key_switch(exec_impl(c1, c2, evk.bootstrap_key()), evk);
``` -/
def gateTail [NeZero N] (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N) (word B l K t : ℕ)
    (combined : Tlwe (ZMod (2 ^ q)) n) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n) : Tlwe (ZMod (2 ^ q)) n :=
  let mu := torusOf q 1 4
  let tv : Trlwe (ZMod (2 ^ q)) N := ⟨0, testVector ((mu.val / 2 : ℕ) : ZMod (2 ^ q))⟩
  keySwitch word q q K t (gateBootstrap q P word B l word q mu tv combined bk) ksk

/-- `HomAnd::exec`: `c1 + c2 - 1/8`, then `gateTail`.

```cpp
TLWE<Torus, n> offset;
offset.b() = -Torus(1u, 8u);

TLWE<Torus, n> combined = leveled::Add<Lwe>::exec_impl(
    offset, leveled::Add<Lwe>::exec_impl(c1, c2));
``` -/
def homAnd [NeZero N] (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N) (word B l K t : ℕ)
    (c1 c2 : Tlwe (ZMod (2 ^ q)) n) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n) : Tlwe (ZMod (2 ^ q)) n :=
  gateTail q P word B l K t (tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd c1 c2)) bk ksk

/-- `HomOr::exec`: `c1 + c2 + 1/8`, then `gateTail`.

```cpp
TLWE<Torus, n> offset;
offset.b() = Torus(1u, 8u);

TLWE<Torus, n> combined = leveled::Add<Lwe>::exec_impl(
    offset, leveled::Add<Lwe>::exec_impl(c1, c2));
``` -/
def homOr [NeZero N] (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N) (word B l K t : ℕ)
    (c1 c2 : Tlwe (ZMod (2 ^ q)) n) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n) : Tlwe (ZMod (2 ^ q)) n :=
  gateTail q P word B l K t (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd c1 c2)) bk ksk

/-- `HomAndNot::exec`: `c1 - c2 + 1/8`, then `gateTail`.

```cpp
TLWE<Torus, n> offset;
offset.b() = Torus(1u, 8u);

TLWE<Torus, n> combined = leveled::Add<Lwe>::exec_impl(
    offset, leveled::Sub<Lwe>::exec_impl(c1, c2));
``` -/
def homAndNot [NeZero N] (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N) (word B l K t : ℕ)
    (c1 c2 : Tlwe (ZMod (2 ^ q)) n) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n) : Tlwe (ZMod (2 ^ q)) n :=
  gateTail q P word B l K t (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub c1 c2)) bk ksk

/-- `HomXor::exec`: `(c1 + c2) + (c1 + c2)`, then `gateTail`.

```cpp
TLWE<Torus, n> sum = leveled::Add<Lwe>::exec_impl(c1, c2);
TLWE<Torus, n> combined = leveled::Add<Lwe>::exec_impl(sum, sum);
``` -/
def homXor [NeZero N] (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N) (word B l K t : ℕ)
    (c1 c2 : Tlwe (ZMod (2 ^ q)) n) (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l)
    (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n) : Tlwe (ZMod (2 ^ q)) n :=
  let sum := tlweAdd c1 c2
  gateTail q P word B l K t (tlweAdd sum sum) bk ksk

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: the keys and the error bound

The theorems below take these as hypotheses.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- The keys a gate runs with. `bk i` is a TRGSW of `z i` under the TRLWE
secret `s`, `B = 2^b`, its rows' noise `E` at most `β`, as in
`trlwePhase_blindRotate`; `bootstrap_key::generate` gives it
(`bootstrapKeyGenerate_isTrgsw`). `ksk i j` is a TLWE of
`s i / K^(j + 1)` under the LWE secret `z`, `K = 2^kb`, its noise `E'` at most
`β'`, as `tlwePhase_keySwitchKeyGenerate` gives. -/
def GateKeys [NeZero N] (q b kb t β β' : ℕ) (s : Fin N → ℕ) (z : Fin n → ℕ)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n) :
    Prop :=
  (∃ E : Fin n → Fin (2 * l) → Fin N → ℤ, (∀ i r j, |E i r j| ≤ β) ∧
    ∀ i, IsTrgsw b (fun j => (s j : ℤ)) (z i) (E i) (bk i)) ∧
  ∃ E' : Fin N → Fin t → ℤ, (∀ i j, |E' i j| ≤ β') ∧
    ∀ i j, tlwePhase (fun i => (z i : ZMod (2 ^ q))) (ksk i j) =
      ((s i * 2 ^ (q - kb * (j + 1)) : ℕ) : ZMod (2 ^ q)) + (E' i j : ZMod (2 ^ q))

/-- The bound on a gate's output error: `BlindRotate`'s, as in
`tlwePhase_gateBootstrap`, plus `KeySwitch`'s, as in `tlwePhase_keySwitch`. -/
def gateErr (n N l B b q β K kb t β' : ℕ) (s : Fin N → ℕ) (z : Fin n → ℕ) : ℤ :=
  n * (2 * l * N * ((B / 2 : ℕ) : ℤ) * β) +
    (∑ i, (z i : ℤ)) * (1 + N) * ((2 ^ (q - b * l) / 2 : ℕ) : ℤ) +
  (N * t * ((K / 2 : ℕ) : ℤ) * β' + ((∑ i, s i : ℕ) : ℤ) * ((2 ^ (q - kb * t) / 2 : ℕ) : ℤ))

/-- `GateKeys` with the noise given: `bk i`'s rows' noise is `E i` and
`ksk i j`'s noise is `E' i j`, with no bound on them. -/
def GateKeysWith [NeZero N] (q b kb t : ℕ) (s : Fin N → ℕ) (z : Fin n → ℕ)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) (E' : Fin N → Fin t → ℤ) : Prop :=
  (∀ i, IsTrgsw b (fun j => (s j : ℤ)) (z i) (E i) (bk i)) ∧
  ∀ i j, tlwePhase (fun i => (z i : ZMod (2 ^ q))) (ksk i j) =
    ((s i * 2 ^ (q - kb * (j + 1)) : ℕ) : ZMod (2 ^ q)) + (E' i j : ZMod (2 ^ q))

/-- The error of a gate's output, written out: `GateBootstrap`'s
(`gateBootstrapErr`) plus `KeySwitch`'s (`keySwitchNoise` and
`keySwitchRound`), for the input `combined` of `gateTail`. Not C++ code. -/
def gateTailErr [NeZero N] (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N) (word B b l K kb t : ℕ)
    (s : Fin N → ℕ) (z : Fin n → ℕ) (combined : Tlwe (ZMod (2 ^ q)) n)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (E : Fin n → Fin (2 * l) → Fin N → ℤ)
    (E' : Fin N → Fin t → ℤ) : ℤ :=
  let mu := torusOf q 1 4
  let c : ZMod (2 ^ q) := ((mu.val / 2 : ℕ) : ZMod (2 ^ q))
  let out := gateBootstrap q P word B l word q mu ⟨0, testVector c⟩ combined bk
  gateBootstrapErr q P word B b l word q (fun j => (s j : ℤ)) c combined z bk E +
    (keySwitchNoise word q q K t out E' + keySwitchRound word q q K kb t out s)

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Lemmas the results below are proved from. Lean checks every step, so there
is no need to read them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

private theorem tlwePhase_const (s : Fin n → ZMod (2 ^ q)) (x : ZMod (2 ^ q)) :
    tlwePhase s (⟨0, x⟩ : Tlwe (ZMod (2 ^ q)) n) = x := by
  simp [tlwePhase]

/-- `N / 2 ≤ φ < 3N / 2` is `1/4 ≤ φ / (2N) < 3/4`, in units of `2^-q`. -/
private theorem inside_iff {q m : ℕ} (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m ≤ q) (φ : ℕ) :
    (N / 2 ≤ φ ∧ φ < 3 * N / 2) ↔
      (2 ^ (q - 2) ≤ φ * 2 ^ (q - m) ∧ φ * 2 ^ (q - m) < 3 * 2 ^ (q - 2)) := by
  obtain ⟨k, rfl⟩ : ∃ k, m = k + 2 := ⟨m - 2, by omega⟩
  have hN : N = 2 * 2 ^ k := by rw [pow_add] at hM; omega
  have h2 : 2 ^ (q - 2) = 2 ^ k * 2 ^ (q - (k + 2)) := by
    rw [← pow_add]; congr 1; omega
  have hp : 0 < 2 ^ (q - (k + 2)) := by positivity
  subst hN
  have e1 : 2 * 2 ^ k / 2 = 2 ^ k := by omega
  have e2 : 3 * (2 * 2 ^ k) / 2 = 3 * 2 ^ k := by omega
  rw [e1, e2, h2, ← mul_assoc, Nat.mul_le_mul_right_iff hp, Nat.mul_lt_mul_right hp]

/-- The rounded phase `φ * 2^(q - m)` as an integer `x` in `[0, 2^q)` that is
`y`, `y + 2^q` or `y - 2^q`, and `GateBootstrap`'s test in terms of `x`. -/
private theorem gate_select [NeZero N] {q m : ℕ} (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m)
    (hmq : m < q) {φ : ℕ} (hφ : φ < 2 * N) {y : ℤ}
    (h : ((φ * 2 ^ (q - m) : ℕ) : ZMod (2 ^ q)) = (y : ZMod (2 ^ q)))
    (hy1 : -(2 ^ q : ℤ) ≤ y) (hy2 : y < 2 * 2 ^ q) :
    ∃ x : ℤ, 0 ≤ x ∧ x < 2 ^ q ∧ (x = y ∨ x = y + 2 ^ q ∨ x = y - 2 ^ q) ∧
      ((N / 2 ≤ φ ∧ φ < 3 * N / 2) ↔ (2 ^ (q - 2) ≤ x ∧ x < 3 * 2 ^ (q - 2))) := by
  have hx : φ * 2 ^ (q - m) < 2 ^ q := by
    calc φ * 2 ^ (q - m) < 2 ^ m * 2 ^ (q - m) :=
          Nat.mul_lt_mul_of_pos_right (by omega) (by positivity)
      _ = 2 ^ q := by rw [← pow_add]; congr 1; omega
  refine ⟨(φ * 2 ^ (q - m) : ℕ), by positivity, by exact_mod_cast hx, ?_, ?_⟩
  · have := lift_mod (M := 2 ^ q) hx (by exact_mod_cast h) (by exact_mod_cast hy1)
      (by exact_mod_cast hy2)
    push_cast at this ⊢
    exact this
  · rw [inside_iff hM hm hmq.le]
    constructor <;> rintro ⟨h1, h2⟩ <;> constructor <;>
      first | exact_mod_cast h1 | exact_mod_cast h2

/-- The shared part of the four gates: `GateBootstrap` and `KeySwitch` with
`mu = 1/4` take the rounded phase `φ` to `1/4` or `0`. -/
private theorem tlwePhase_gateTail_err [NeZero N] {word q B b K kb t m : ℕ}
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (hw : word ≤ 64)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < q)
    (s : Fin N → ℕ) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) (E' : Fin N → Fin t → ℤ)
    (hkeys : GateKeysWith q b kb t s z bk ksk E E') (combined : Tlwe (ZMod (2 ^ q)) n) :
    ∃ φ : ℕ, φ < 2 * N ∧
      ((φ * 2 ^ (q - m) : ℕ) : ZMod (2 ^ q)) =
        tlwePhase (fun i => (z i : ZMod (2 ^ q))) combined +
          (gateBootstrapRound (N := N) word q m combined z : ZMod (2 ^ q)) ∧
      tlwePhase (fun i => (z i : ZMod (2 ^ q))) (gateTail q P word B l K t combined bk ksk) =
        ((if N / 2 ≤ φ ∧ φ < 3 * N / 2 then 2 ^ (q - 2) else 0 : ℕ) : ZMod (2 ^ q)) +
          (gateTailErr q P word B b l K kb t s z combined bk E E' : ZMod (2 ^ q)) := by
  obtain ⟨hbk, hksk⟩ := hkeys
  have hsq : (fun j => ((s j : ℤ) : ZMod (2 ^ q))) = fun j => (s j : ZMod (2 ^ q)) :=
    funext fun _ => Int.cast_natCast _
  obtain ⟨φ, hφ, hround, hgb⟩ :=
    tlwePhase_gateBootstrap_err (s := fun j => (s j : ℤ)) ⟨hB, hb, hl, hq⟩ P hP hM hm hmq
      (torusOf q 1 4) (((torusOf q 1 4).val / 2 : ℕ) : ZMod (2 ^ q)) combined z hz bk E hbk
  have hks := tlwePhase_keySwitch_widen_err (K := K) (b := kb) (t := t) hq (by omega) le_rfl
    (fun i => (z i : ZMod (2 ^ q)))
    (gateBootstrap q P word B l word q (torusOf q 1 4)
      ⟨0, testVector (((torusOf q 1 4).val / 2 : ℕ) : ZMod (2 ^ q))⟩ combined bk)
    ksk s E' hksk
  refine ⟨φ, hφ, hround, ?_⟩
  simp only [gateTail, gateTailErr]
  rw [hks, Nat.sub_self, pow_zero, mul_one, ZMod.natCast_zmod_val, ← hsq, hgb]
  obtain ⟨p, rfl⟩ : ∃ p, q = p + 3 := ⟨q - 3, by omega⟩
  have hmu : (torusOf (p + 3) 1 4).val / 2 = 2 ^ p := by
    rw [show (4 : ℕ) = 2 ^ 2 by norm_num, torusOf_val (by omega), ZMod.val_natCast,
      Nat.mod_eq_of_lt (Nat.pow_lt_pow_right (by norm_num) (by omega))]
    rw [show p + 3 - 2 = p + 1 by omega, pow_succ]; omega
  rw [hmu, show p + 3 - 2 = p + 1 by omega]
  split_ifs <;> push_cast <;> ring

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- With the noise at most `β` and `β'` and `s` binary, `|gateTailErr| ≤ gateErr`. -/
theorem abs_gateTailErr_le [NeZero N] {word q B b β K kb t β' : ℕ}
    (hG : GadgetParams word q B b l)
    (P : PolyMul (ZMod (2 ^ q)) N) (hK : K = 2 ^ kb) (hkb : 1 ≤ kb) (ht : kb * t ≤ q)
    (s : Fin N → ℕ) (hs : ∀ j, s j ≤ 1) (z : Fin n → ℕ) (combined : Tlwe (ZMod (2 ^ q)) n)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (E : Fin n → Fin (2 * l) → Fin N → ℤ)
    (E' : Fin N → Fin t → ℤ) (hE : ∀ i r j, |E i r j| ≤ β) (hE' : ∀ i j, |E' i j| ≤ β') :
    |gateTailErr q P word B b l K kb t s z combined bk E E'| ≤
      gateErr n N l B b q β K kb t β' s z := by
  obtain ⟨-, -, -, hq⟩ := id hG
  have h1 := abs_blindRotateErr_le hG P (fun j => (s j : ℤ))
    (fun j => by simpa using hs j)
    ⟨0, testVector (((torusOf q 1 4).val / 2 : ℕ) : ZMod (2 ^ q))⟩
    (fun i : Fin (n + 1) => if h : (i : ℕ) < n then
      modSwitchTorus word q (2 * N) (combined.a ⟨i, h⟩).val
    else modSwitchTorus word q (2 * N) combined.b.val) z bk E hE ⟨0, NeZero.pos N⟩
  have h2 := abs_keySwitchNoise_le hK hkb ht hq (gateBootstrap q P word B l word q
    (torusOf q 1 4) ⟨0, testVector (((torusOf q 1 4).val / 2 : ℕ) : ZMod (2 ^ q))⟩
    combined bk) E' hE'
  have h3 := abs_keySwitchRound_le hK hkb ht hq (gateBootstrap q P word B l word q
    (torusOf q 1 4) ⟨0, testVector (((torusOf q 1 4).val / 2 : ℕ) : ZMod (2 ^ q))⟩
    combined bk) s
  generalize hx : blindRotateErr q P word B b l (fun j => (s j : ℤ))
    ⟨0, testVector (((torusOf q 1 4).val / 2 : ℕ) : ZMod (2 ^ q))⟩
    (fun i : Fin (n + 1) => if h : (i : ℕ) < n then
      modSwitchTorus word q (2 * N) (combined.a ⟨i, h⟩).val
    else modSwitchTorus word q (2 * N) combined.b.val) z bk E n ⟨0, NeZero.pos N⟩ = x at h1
  generalize hy : keySwitchNoise word q q K t (gateBootstrap q P word B l word q
    (torusOf q 1 4) ⟨0, testVector (((torusOf q 1 4).val / 2 : ℕ) : ZMod (2 ^ q))⟩
    combined bk) E' = y at h2
  generalize hw : keySwitchRound word q q K kb t (gateBootstrap q P word B l word q
    (torusOf q 1 4) ⟨0, testVector (((torusOf q 1 4).val / 2 : ℕ) : ZMod (2 ^ q))⟩
    combined bk) s = w at h3
  have heq : gateTailErr q P word B b l K kb t s z combined bk E E' = x + (y + w) := by
    rw [← hx, ← hy, ← hw]; rfl
  rw [heq, gateErr]
  have := abs_add_le x (y + w)
  have := abs_add_le y w
  linarith

/-- With the keys of `GateKeysWith`, `2N = 2^m`, and inputs of phase
`x1 / 4 + e1` and `x2 / 4 + e2` under the LWE secret `z`: if the error of the
input to `GateBootstrap`, `e1 + e2` plus the rounding to multiples of
`1 / (2N)`, is below `1/8`, `HomAnd`'s output has phase `(x1 && x2) / 4` plus
`gateTailErr`. -/
theorem tlwePhase_homAnd_err [NeZero N] {word q B b K kb t m : ℕ}
    (hG : GadgetParams word q B b l) (hw : word ≤ 64)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < q)
    (s : Fin N → ℕ) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) (E' : Fin N → Fin t → ℤ)
    (hkeys : GateKeysWith q b kb t s z bk ksk E E')
    (c1 c2 : Tlwe (ZMod (2 ^ q)) n) (x1 x2 : Bool) (e1 e2 : ℤ)
    (hc1 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c1 =
      ((x1.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e1 : ZMod (2 ^ q)))
    (hc2 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c2 =
      ((x2.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e2 : ZMod (2 ^ q)))
    (hmargin : 8 * |e1 + e2 +
      gateBootstrapRound (N := N) word q m
        (tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd c1 c2)) z| < 2 ^ q) :
    tlwePhase (fun i => (z i : ZMod (2 ^ q))) (homAnd q P word B l K t c1 c2 bk ksk) =
      (((x1 && x2).toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) +
        (gateTailErr q P word B b l K kb t s z
          (tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd c1 c2)) bk E E' : ZMod (2 ^ q)) := by
  obtain ⟨hB, hb, hl, hq⟩ := id hG
  obtain ⟨φ, hφ, hround, hout⟩ :=
    tlwePhase_gateTail_err hB hb hl hq hw P hP hM hm hmq s z hz bk ksk E E' hkeys
      (tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd c1 c2))
  set r := gateBootstrapRound (N := N) word q m
    (tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd c1 c2)) z with hrdef
  rw [homAnd, hout]
  congr 2
  obtain ⟨p, rfl⟩ : ∃ p, q = p + 3 := ⟨q - 3, by omega⟩
  rw [tlwePhase_add, tlwePhase_add, tlwePhase_const, hc1, hc2,
    show (8 : ℕ) = 2 ^ 3 by norm_num, torusOf_val (by omega)] at hround
  simp only [show p + 3 - 2 = p + 1 by omega, show p + 3 - 3 = p by omega] at hround ⊢
  have hy : ((φ * 2 ^ (p + 3 - m) : ℕ) : ZMod (2 ^ (p + 3))) =
      (((x1.toNat + x2.toNat : ℕ) * (2 * 2 ^ p) - 2 ^ p + e1 + e2 + r : ℤ) :
        ZMod (2 ^ (p + 3))) := by
    rw [hround]; push_cast; ring
  rw [pow_succ]
  have h8 : (2 : ℤ) ^ (p + 3) = 8 * 2 ^ p := by rw [pow_add]; ring
  obtain ⟨hy1, hy2⟩ := abs_lt.mp (show |e1 + e2 + r| < 2 ^ p by
    rw [h8] at hmargin; linarith)
  have hQ : ((2 ^ p : ℕ) : ℤ) = (2 : ℤ) ^ p := by push_cast; rfl
  have hQ0 : (0 : ℤ) < 2 ^ p := by positivity
  obtain ⟨x, hx0, hx1, hxy, hiff⟩ := gate_select hM hm (by omega) hφ hy
    (by rw [h8]; cases x1 <;> cases x2 <;> simp <;> linarith)
    (by rw [h8]; cases x1 <;> cases x2 <;> simp <;> linarith)
  rw [show p + 3 - 2 = p + 1 by omega, pow_succ] at hiff
  rw [h8] at hx1 hxy
  simp only [hiff]
  rw [← hQ] at hiff hx1 hxy hy1 hy2 hQ0
  generalize 2 ^ p = Q at *
  cases x1 <;> cases x2 <;> simp at hxy ⊢ <;> omega


/-- With the keys of `GateKeys`, `2N = 2^m`, and inputs of phase
`x1 / 4 + e1` and `x2 / 4 + e2` under the LWE secret `z`, `|e1|, |e2| ≤ α`:
if `4α`, plus the bound `(1 + ∑ i, z i) * 2^(q - m)` on twice the rounding to
multiples of `1 / (2N)`, is below `1/4`, `HomAnd`'s output has phase
`(x1 && x2) / 4` plus an error of at most `gateErr`. -/
theorem tlwePhase_homAnd [NeZero N] {word q B b β K kb t β' m : ℕ}
    (hG : GadgetParams word q B b l) (hw : word ≤ 64)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < q)
    (hK : K = 2 ^ kb) (hkb : 1 ≤ kb) (ht : kb * t ≤ q)
    (s : Fin N → ℕ) (hs : ∀ j, s j ≤ 1) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (hkeys : GateKeys q b kb t β β' s z bk ksk)
    (c1 c2 : Tlwe (ZMod (2 ^ q)) n) (x1 x2 : Bool) (e1 e2 α : ℤ)
    (he1 : |e1| ≤ α) (he2 : |e2| ≤ α)
    (hc1 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c1 =
      ((x1.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e1 : ZMod (2 ^ q)))
    (hc2 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c2 =
      ((x2.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e2 : ZMod (2 ^ q)))
    (hα : 4 * α + (1 + ∑ i, (z i : ℤ)) * 2 ^ (q - m) < 2 ^ (q - 2)) :
    ∃ err : ℤ, |err| ≤ gateErr n N l B b q β K kb t β' s z ∧
      tlwePhase (fun i => (z i : ZMod (2 ^ q))) (homAnd q P word B l K t c1 c2 bk ksk) =
        (((x1 && x2).toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (err : ZMod (2 ^ q)) := by
  obtain ⟨-, -, -, hq⟩ := id hG
  obtain ⟨⟨E, hE, hbk⟩, E', hE', hksk⟩ := hkeys
  have hr := abs_gateBootstrapRound_le (N := N) hM hq hw hmq
    (tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd c1 c2)) z
  refine ⟨_, abs_gateTailErr_le hG P hK hkb ht s hs z
      (tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd c1 c2)) bk E E' hE hE',
    tlwePhase_homAnd_err hG hw P hP hM hm hmq s z hz bk ksk E E' ⟨hbk, hksk⟩
      c1 c2 x1 x2 e1 e2 hc1 hc2 ?_⟩
  set r := gateBootstrapRound (N := N) word q m (tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd c1 c2)) z
  have h1 : |e1 + e2 + r| ≤ |e1| + |e2| + |r| :=
    (abs_add_le _ _).trans (by linarith [abs_add_le e1 e2])
  have hq4 : (2 : ℤ) ^ q = 4 * 2 ^ (q - 2) := by
    rw [show (4 : ℤ) = 2 ^ 2 by norm_num, ← pow_add]; congr 1; omega
  linarith
/-- With the keys of `GateKeysWith`, `2N = 2^m`, and inputs of phase
`x1 / 4 + e1` and `x2 / 4 + e2` under the LWE secret `z`: if the error of the
input to `GateBootstrap`, `e1 + e2` plus the rounding to multiples of
`1 / (2N)`, is below `1/8`, `HomOr`'s output has phase `(x1 || x2) / 4` plus
`gateTailErr`. -/
theorem tlwePhase_homOr_err [NeZero N] {word q B b K kb t m : ℕ}
    (hG : GadgetParams word q B b l) (hw : word ≤ 64)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < q)
    (s : Fin N → ℕ) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) (E' : Fin N → Fin t → ℤ)
    (hkeys : GateKeysWith q b kb t s z bk ksk E E')
    (c1 c2 : Tlwe (ZMod (2 ^ q)) n) (x1 x2 : Bool) (e1 e2 : ℤ)
    (hc1 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c1 =
      ((x1.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e1 : ZMod (2 ^ q)))
    (hc2 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c2 =
      ((x2.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e2 : ZMod (2 ^ q)))
    (hmargin : 8 * |e1 + e2 +
      gateBootstrapRound (N := N) word q m
        (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd c1 c2)) z| < 2 ^ q) :
    tlwePhase (fun i => (z i : ZMod (2 ^ q))) (homOr q P word B l K t c1 c2 bk ksk) =
      (((x1 || x2).toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) +
        (gateTailErr q P word B b l K kb t s z
          (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd c1 c2)) bk E E' : ZMod (2 ^ q)) := by
  obtain ⟨hB, hb, hl, hq⟩ := id hG
  obtain ⟨φ, hφ, hround, hout⟩ :=
    tlwePhase_gateTail_err hB hb hl hq hw P hP hM hm hmq s z hz bk ksk E E' hkeys
      (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd c1 c2))
  set r := gateBootstrapRound (N := N) word q m
    (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd c1 c2)) z with hrdef
  rw [homOr, hout]
  congr 2
  obtain ⟨p, rfl⟩ : ∃ p, q = p + 3 := ⟨q - 3, by omega⟩
  rw [tlwePhase_add, tlwePhase_add, tlwePhase_const, hc1, hc2,
    show (8 : ℕ) = 2 ^ 3 by norm_num, torusOf_val (by omega)] at hround
  simp only [show p + 3 - 2 = p + 1 by omega, show p + 3 - 3 = p by omega] at hround ⊢
  have hy : ((φ * 2 ^ (p + 3 - m) : ℕ) : ZMod (2 ^ (p + 3))) =
      (((x1.toNat + x2.toNat : ℕ) * (2 * 2 ^ p) + 2 ^ p + e1 + e2 + r : ℤ) :
        ZMod (2 ^ (p + 3))) := by
    rw [hround]; push_cast; ring
  rw [pow_succ]
  have h8 : (2 : ℤ) ^ (p + 3) = 8 * 2 ^ p := by rw [pow_add]; ring
  obtain ⟨hy1, hy2⟩ := abs_lt.mp (show |e1 + e2 + r| < 2 ^ p by
    rw [h8] at hmargin; linarith)
  have hQ : ((2 ^ p : ℕ) : ℤ) = (2 : ℤ) ^ p := by push_cast; rfl
  have hQ0 : (0 : ℤ) < 2 ^ p := by positivity
  obtain ⟨x, hx0, hx1, hxy, hiff⟩ := gate_select hM hm (by omega) hφ hy
    (by rw [h8]; cases x1 <;> cases x2 <;> simp <;> linarith)
    (by rw [h8]; cases x1 <;> cases x2 <;> simp <;> linarith)
  rw [show p + 3 - 2 = p + 1 by omega, pow_succ] at hiff
  rw [h8] at hx1 hxy
  simp only [hiff]
  rw [← hQ] at hiff hx1 hxy hy1 hy2 hQ0
  generalize 2 ^ p = Q at *
  cases x1 <;> cases x2 <;> simp at hxy ⊢ <;> omega


/-- With the keys of `GateKeys`, `2N = 2^m`, and inputs of phase
`x1 / 4 + e1` and `x2 / 4 + e2` under the LWE secret `z`, `|e1|, |e2| ≤ α`:
if `4α`, plus the bound `(1 + ∑ i, z i) * 2^(q - m)` on twice the rounding to
multiples of `1 / (2N)`, is below `1/4`, `HomOr`'s output has phase
`(x1 || x2) / 4` plus an error of at most `gateErr`. -/
theorem tlwePhase_homOr [NeZero N] {word q B b β K kb t β' m : ℕ}
    (hG : GadgetParams word q B b l) (hw : word ≤ 64)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < q)
    (hK : K = 2 ^ kb) (hkb : 1 ≤ kb) (ht : kb * t ≤ q)
    (s : Fin N → ℕ) (hs : ∀ j, s j ≤ 1) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (hkeys : GateKeys q b kb t β β' s z bk ksk)
    (c1 c2 : Tlwe (ZMod (2 ^ q)) n) (x1 x2 : Bool) (e1 e2 α : ℤ)
    (he1 : |e1| ≤ α) (he2 : |e2| ≤ α)
    (hc1 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c1 =
      ((x1.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e1 : ZMod (2 ^ q)))
    (hc2 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c2 =
      ((x2.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e2 : ZMod (2 ^ q)))
    (hα : 4 * α + (1 + ∑ i, (z i : ℤ)) * 2 ^ (q - m) < 2 ^ (q - 2)) :
    ∃ err : ℤ, |err| ≤ gateErr n N l B b q β K kb t β' s z ∧
      tlwePhase (fun i => (z i : ZMod (2 ^ q))) (homOr q P word B l K t c1 c2 bk ksk) =
        (((x1 || x2).toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (err : ZMod (2 ^ q)) := by
  obtain ⟨-, -, -, hq⟩ := id hG
  obtain ⟨⟨E, hE, hbk⟩, E', hE', hksk⟩ := hkeys
  have hr := abs_gateBootstrapRound_le (N := N) hM hq hw hmq
    (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd c1 c2)) z
  refine ⟨_, abs_gateTailErr_le hG P hK hkb ht s hs z
      (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd c1 c2)) bk E E' hE hE',
    tlwePhase_homOr_err hG hw P hP hM hm hmq s z hz bk ksk E E' ⟨hbk, hksk⟩
      c1 c2 x1 x2 e1 e2 hc1 hc2 ?_⟩
  set r := gateBootstrapRound (N := N) word q m (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd c1 c2)) z
  have h1 : |e1 + e2 + r| ≤ |e1| + |e2| + |r| :=
    (abs_add_le _ _).trans (by linarith [abs_add_le e1 e2])
  have hq4 : (2 : ℤ) ^ q = 4 * 2 ^ (q - 2) := by
    rw [show (4 : ℤ) = 2 ^ 2 by norm_num, ← pow_add]; congr 1; omega
  linarith
/-- With the keys of `GateKeysWith`, `2N = 2^m`, and inputs of phase
`x1 / 4 + e1` and `x2 / 4 + e2` under the LWE secret `z`: if the error of the
input to `GateBootstrap`, `e1 - e2` plus the rounding to multiples of
`1 / (2N)`, is below `1/8`, `HomAndNot`'s output has phase `(x1 && !x2) / 4` plus
`gateTailErr`. -/
theorem tlwePhase_homAndNot_err [NeZero N] {word q B b K kb t m : ℕ}
    (hG : GadgetParams word q B b l) (hw : word ≤ 64)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < q)
    (s : Fin N → ℕ) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) (E' : Fin N → Fin t → ℤ)
    (hkeys : GateKeysWith q b kb t s z bk ksk E E')
    (c1 c2 : Tlwe (ZMod (2 ^ q)) n) (x1 x2 : Bool) (e1 e2 : ℤ)
    (hc1 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c1 =
      ((x1.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e1 : ZMod (2 ^ q)))
    (hc2 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c2 =
      ((x2.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e2 : ZMod (2 ^ q)))
    (hmargin : 8 * |e1 - e2 +
      gateBootstrapRound (N := N) word q m
        (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub c1 c2)) z| < 2 ^ q) :
    tlwePhase (fun i => (z i : ZMod (2 ^ q))) (homAndNot q P word B l K t c1 c2 bk ksk) =
      (((x1 && !x2).toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) +
        (gateTailErr q P word B b l K kb t s z
          (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub c1 c2)) bk E E' : ZMod (2 ^ q)) := by
  obtain ⟨hB, hb, hl, hq⟩ := id hG
  obtain ⟨φ, hφ, hround, hout⟩ :=
    tlwePhase_gateTail_err hB hb hl hq hw P hP hM hm hmq s z hz bk ksk E E' hkeys
      (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub c1 c2))
  set r := gateBootstrapRound (N := N) word q m
    (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub c1 c2)) z with hrdef
  rw [homAndNot, hout]
  congr 2
  obtain ⟨p, rfl⟩ : ∃ p, q = p + 3 := ⟨q - 3, by omega⟩
  rw [tlwePhase_add, tlwePhase_sub, tlwePhase_const, hc1, hc2,
    show (8 : ℕ) = 2 ^ 3 by norm_num, torusOf_val (by omega)] at hround
  simp only [show p + 3 - 2 = p + 1 by omega, show p + 3 - 3 = p by omega] at hround ⊢
  have hy : ((φ * 2 ^ (p + 3 - m) : ℕ) : ZMod (2 ^ (p + 3))) =
      ((x1.toNat * (2 * 2 ^ p) - x2.toNat * (2 * 2 ^ p) + 2 ^ p + e1 - e2 + r : ℤ) :
        ZMod (2 ^ (p + 3))) := by
    rw [hround]; push_cast; ring
  rw [pow_succ]
  have h8 : (2 : ℤ) ^ (p + 3) = 8 * 2 ^ p := by rw [pow_add]; ring
  obtain ⟨hy1, hy2⟩ := abs_lt.mp (show |e1 - e2 + r| < 2 ^ p by
    rw [h8] at hmargin; linarith)
  have hQ : ((2 ^ p : ℕ) : ℤ) = (2 : ℤ) ^ p := by push_cast; rfl
  have hQ0 : (0 : ℤ) < 2 ^ p := by positivity
  obtain ⟨x, hx0, hx1, hxy, hiff⟩ := gate_select hM hm (by omega) hφ hy
    (by rw [h8]; cases x1 <;> cases x2 <;> simp <;> linarith)
    (by rw [h8]; cases x1 <;> cases x2 <;> simp <;> linarith)
  rw [show p + 3 - 2 = p + 1 by omega, pow_succ] at hiff
  rw [h8] at hx1 hxy
  simp only [hiff]
  rw [← hQ] at hiff hx1 hxy hy1 hy2 hQ0
  generalize 2 ^ p = Q at *
  cases x1 <;> cases x2 <;> simp at hxy ⊢ <;> omega


/-- With the keys of `GateKeys`, `2N = 2^m`, and inputs of phase
`x1 / 4 + e1` and `x2 / 4 + e2` under the LWE secret `z`, `|e1|, |e2| ≤ α`:
if `4α`, plus the bound `(1 + ∑ i, z i) * 2^(q - m)` on twice the rounding to
multiples of `1 / (2N)`, is below `1/4`, `HomAndNot`'s output has phase
`(x1 && !x2) / 4` plus an error of at most `gateErr`. -/
theorem tlwePhase_homAndNot [NeZero N] {word q B b β K kb t β' m : ℕ}
    (hG : GadgetParams word q B b l) (hw : word ≤ 64)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < q)
    (hK : K = 2 ^ kb) (hkb : 1 ≤ kb) (ht : kb * t ≤ q)
    (s : Fin N → ℕ) (hs : ∀ j, s j ≤ 1) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (hkeys : GateKeys q b kb t β β' s z bk ksk)
    (c1 c2 : Tlwe (ZMod (2 ^ q)) n) (x1 x2 : Bool) (e1 e2 α : ℤ)
    (he1 : |e1| ≤ α) (he2 : |e2| ≤ α)
    (hc1 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c1 =
      ((x1.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e1 : ZMod (2 ^ q)))
    (hc2 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c2 =
      ((x2.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e2 : ZMod (2 ^ q)))
    (hα : 4 * α + (1 + ∑ i, (z i : ℤ)) * 2 ^ (q - m) < 2 ^ (q - 2)) :
    ∃ err : ℤ, |err| ≤ gateErr n N l B b q β K kb t β' s z ∧
      tlwePhase (fun i => (z i : ZMod (2 ^ q))) (homAndNot q P word B l K t c1 c2 bk ksk) =
        (((x1 && !x2).toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (err : ZMod (2 ^ q)) := by
  obtain ⟨-, -, -, hq⟩ := id hG
  obtain ⟨⟨E, hE, hbk⟩, E', hE', hksk⟩ := hkeys
  have hr := abs_gateBootstrapRound_le (N := N) hM hq hw hmq
    (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub c1 c2)) z
  refine ⟨_, abs_gateTailErr_le hG P hK hkb ht s hs z
      (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub c1 c2)) bk E E' hE hE',
    tlwePhase_homAndNot_err hG hw P hP hM hm hmq s z hz bk ksk E E' ⟨hbk, hksk⟩
      c1 c2 x1 x2 e1 e2 hc1 hc2 ?_⟩
  set r := gateBootstrapRound (N := N) word q m (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub c1 c2)) z
  have h1 : |e1 - e2 + r| ≤ |e1| + |e2| + |r| :=
    (abs_add_le _ _).trans (by linarith [abs_sub e1 e2])
  have hq4 : (2 : ℤ) ^ q = 4 * 2 ^ (q - 2) := by
    rw [show (4 : ℤ) = 2 ^ 2 by norm_num, ← pow_add]; congr 1; omega
  linarith
/-- With the keys of `GateKeysWith`, `2N = 2^m`, and inputs of phase
`x1 / 4 + e1` and `x2 / 4 + e2` under the LWE secret `z`: if the error of the
input to `GateBootstrap`, `2 * e1 + 2 * e2` plus the rounding to multiples of
`1 / (2N)`, is below `1/4`, `HomXor`'s output has phase `(x1 ^^ x2) / 4` plus
`gateTailErr`. -/
theorem tlwePhase_homXor_err [NeZero N] {word q B b K kb t m : ℕ}
    (hG : GadgetParams word q B b l) (hw : word ≤ 64)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < q)
    (s : Fin N → ℕ) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) (E' : Fin N → Fin t → ℤ)
    (hkeys : GateKeysWith q b kb t s z bk ksk E E')
    (c1 c2 : Tlwe (ZMod (2 ^ q)) n) (x1 x2 : Bool) (e1 e2 : ℤ)
    (hc1 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c1 =
      ((x1.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e1 : ZMod (2 ^ q)))
    (hc2 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c2 =
      ((x2.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e2 : ZMod (2 ^ q)))
    (hmargin : 4 * |2 * e1 + 2 * e2 +
      gateBootstrapRound (N := N) word q m
        (tlweAdd (tlweAdd c1 c2) (tlweAdd c1 c2)) z| < 2 ^ q) :
    tlwePhase (fun i => (z i : ZMod (2 ^ q))) (homXor q P word B l K t c1 c2 bk ksk) =
      (((x1 ^^ x2).toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) +
        (gateTailErr q P word B b l K kb t s z
          (tlweAdd (tlweAdd c1 c2) (tlweAdd c1 c2)) bk E E' : ZMod (2 ^ q)) := by
  obtain ⟨hB, hb, hl, hq⟩ := id hG
  obtain ⟨φ, hφ, hround, hout⟩ :=
    tlwePhase_gateTail_err hB hb hl hq hw P hP hM hm hmq s z hz bk ksk E E' hkeys
      (tlweAdd (tlweAdd c1 c2) (tlweAdd c1 c2))
  set r := gateBootstrapRound (N := N) word q m
    (tlweAdd (tlweAdd c1 c2) (tlweAdd c1 c2)) z with hrdef
  rw [homXor, hout]
  congr 2
  obtain ⟨p, rfl⟩ : ∃ p, q = p + 3 := ⟨q - 3, by omega⟩
  rw [tlwePhase_add, tlwePhase_add, hc1, hc2] at hround
  simp only [show p + 3 - 2 = p + 1 by omega] at hround ⊢
  have hy : ((φ * 2 ^ (p + 3 - m) : ℕ) : ZMod (2 ^ (p + 3))) =
      (((x1.toNat + x2.toNat : ℕ) * (4 * 2 ^ p) + 2 * e1 + 2 * e2 + r : ℤ) :
        ZMod (2 ^ (p + 3))) := by
    rw [hround]; push_cast; ring
  rw [pow_succ]
  have h8 : (2 : ℤ) ^ (p + 3) = 8 * 2 ^ p := by rw [pow_add]; ring
  obtain ⟨hy1, hy2⟩ := abs_lt.mp (show |2 * e1 + 2 * e2 + r| < 2 * 2 ^ p by
    rw [h8] at hmargin; linarith)
  have hQ : ((2 ^ p : ℕ) : ℤ) = (2 : ℤ) ^ p := by push_cast; rfl
  have hQ0 : (0 : ℤ) < 2 ^ p := by positivity
  obtain ⟨x, hx0, hx1, hxy, hiff⟩ := gate_select hM hm (by omega) hφ hy
    (by rw [h8]; cases x1 <;> cases x2 <;> simp <;> linarith)
    (by rw [h8]; cases x1 <;> cases x2 <;> simp <;> linarith)
  rw [show p + 3 - 2 = p + 1 by omega, pow_succ] at hiff
  rw [h8] at hx1 hxy
  simp only [hiff]
  rw [← hQ] at hiff hx1 hxy hy1 hy2 hQ0
  generalize 2 ^ p = Q at *
  cases x1 <;> cases x2 <;> simp at hxy ⊢ <;> omega


/-- With the keys of `GateKeys`, `2N = 2^m`, and inputs of phase
`x1 / 4 + e1` and `x2 / 4 + e2` under the LWE secret `z`, `|e1|, |e2| ≤ α`:
if `8α`, plus the bound `(1 + ∑ i, z i) * 2^(q - m)` on twice the rounding to
multiples of `1 / (2N)`, is below `1/2`, `HomXor`'s output has phase
`(x1 ^^ x2) / 4` plus an error of at most `gateErr`. -/
theorem tlwePhase_homXor [NeZero N] {word q B b β K kb t β' m : ℕ}
    (hG : GadgetParams word q B b l) (hw : word ≤ 64)
    (P : PolyMul (ZMod (2 ^ q)) N) (hP : P.Sums (2 * l) (B / 2))
    (hM : 2 * N = 2 ^ m) (hm : 2 ≤ m) (hmq : m < q)
    (hK : K = 2 ^ kb) (hkb : 1 ≤ kb) (ht : kb * t ≤ q)
    (s : Fin N → ℕ) (hs : ∀ j, s j ≤ 1) (z : Fin n → ℕ) (hz : ∀ i, z i ≤ 1)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n)
    (hkeys : GateKeys q b kb t β β' s z bk ksk)
    (c1 c2 : Tlwe (ZMod (2 ^ q)) n) (x1 x2 : Bool) (e1 e2 α : ℤ)
    (he1 : |e1| ≤ α) (he2 : |e2| ≤ α)
    (hc1 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c1 =
      ((x1.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e1 : ZMod (2 ^ q)))
    (hc2 : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c2 =
      ((x2.toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (e2 : ZMod (2 ^ q)))
    (hα : 8 * α + (1 + ∑ i, (z i : ℤ)) * 2 ^ (q - m) < 2 ^ (q - 1)) :
    ∃ err : ℤ, |err| ≤ gateErr n N l B b q β K kb t β' s z ∧
      tlwePhase (fun i => (z i : ZMod (2 ^ q))) (homXor q P word B l K t c1 c2 bk ksk) =
        (((x1 ^^ x2).toNat * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (err : ZMod (2 ^ q)) := by
  obtain ⟨-, -, -, hq⟩ := id hG
  obtain ⟨⟨E, hE, hbk⟩, E', hE', hksk⟩ := hkeys
  have hr := abs_gateBootstrapRound_le (N := N) hM hq hw hmq
    (tlweAdd (tlweAdd c1 c2) (tlweAdd c1 c2)) z
  refine ⟨_, abs_gateTailErr_le hG P hK hkb ht s hs z
      (tlweAdd (tlweAdd c1 c2) (tlweAdd c1 c2)) bk E E' hE hE',
    tlwePhase_homXor_err hG hw P hP hM hm hmq s z hz bk ksk E E' ⟨hbk, hksk⟩
      c1 c2 x1 x2 e1 e2 hc1 hc2 ?_⟩
  set r := gateBootstrapRound (N := N) word q m (tlweAdd (tlweAdd c1 c2) (tlweAdd c1 c2)) z
  have h1 : |2 * e1 + 2 * e2 + r| ≤ 2 * |e1| + 2 * |e2| + |r| := by
    have := abs_add_le (2 * e1) (2 * e2)
    rw [abs_mul, abs_mul, abs_two] at this
    exact (abs_add_le _ _).trans (by linarith)
  have hq2 : (2 : ℤ) ^ q = 2 * 2 ^ (q - 1) := by
    rw [← pow_succ']; congr 1; omega
  linarith

end Torqus
