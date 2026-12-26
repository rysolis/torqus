/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.GateBootstrap
public import TorqusProofs.KeySwitch

/-!
# Gates

`HomAnd`, `HomOr`, `HomAndNot` and `HomXor`, each run as its `exec` runs it:
combine the inputs, `GateBootstrap`, then `key_switch`. A bit `x` is the torus
point `x / 4`, tick `x` of a `Dial<4>`. If the inputs' errors and the rounding
to multiples of `1 / (2N)` stay within the margin, the output's phase is the
gate's bit `/ 4` plus the errors of `BlindRotate` and `KeySwitch`, and
`Dial<4>` reads the decrypted output as that bit while that error is below
`1 / 8`.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {N l n : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare the definitions with `include/tfhe/gate/hom_and.hpp`, `hom_or.hpp`,
`hom_and_not.hpp`, `hom_xor.hpp`, `include/tfhe/cipher/cipher.hpp` and
`include/tfhe/cipher/dial.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `ModTorus<q, Word>(raw, resolution)`: `floor(raw * 2^q / resolution) mod 2^q`,
as its comment says. -/
def torusOf (q raw resolution : ℕ) : ZMod (2 ^ q) :=
  ((raw * 2 ^ q / resolution : ℕ) : ZMod (2 ^ q))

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

/-- `Dial::nearest_tick(raw)` for `Resolution = R`, in `uint64_t`: `raw < 2^64`
and `R < 2^32`, so `a` and `b` do not wrap.

```cpp
const uint64_t a = (raw >> 32) * Resolution;
const uint64_t b = (raw & 0xFFFFFFFFu) * Resolution;
const uint64_t a_low = a << 32;
const uint64_t low = a_low + b;
uint64_t hi = (a >> 32) + (low < a_low ? 1 : 0);
const uint64_t rounded = low + (uint64_t{1} << 63);
hi += rounded < low ? 1 : 0;
return static_cast<uint32_t>(hi % Resolution);
``` -/
def nearestTick (R raw : ℕ) : ℕ :=
  let a := raw / 2 ^ 32 * R
  let b := raw % 2 ^ 32 * R
  let aLow := a * 2 ^ 32 % 2 ^ 64
  let low := (aLow + b) % 2 ^ 64
  let hi := a / 2 ^ 32 + if low < aLow then 1 else 0
  let rounded := (low + 2 ^ 63) % 2 ^ 64
  (hi + if rounded < low then 1 else 0) % R

/-- `Dial<R>(v).index()` for `v` the value of a `ModTorus<q, Word>`: the
constructor keeps `ModTorus<64, uint64_t>(nearest_tick(widen(v)), R)`, and
`index()` is `nearest_tick` of that.

```cpp
constexpr explicit Dial(Torus value)
    : value_(nearest_tick(widen(value)), Resolution) {}
constexpr uint32_t index() const { return nearest_tick(value_.value()); }

static constexpr uint64_t widen(Torus value) {
  return static_cast<uint64_t>(value.value()) << (64 - Torus::qbit);
}
``` -/
def dialIndex (R q v : ℕ) : ℕ :=
  nearestTick R (torusOf 64 (nearestTick R (v * 2 ^ (64 - q) % 2 ^ 64)) R).val

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: the keys and the error bound

The theorems below take these as hypotheses.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- The keys a gate runs with. `bk i` is a TRGSW of `z i` under the TRLWE
secret `s`, `B = 2^b`, its rows' noise `E` at most `β`, as in
`trlwePhase_blindRotate`; `bootstrap_key::generate` gives it
(`trlwePhase_bootstrapKeyGenerate_rowA` and `_rowB`). `ksk i j` is a TLWE of
`s i / K^(j + 1)` under the LWE secret `z`, `K = 2^kb`, its noise `E'` at most
`β'`, as `tlwePhase_keySwitchKeyGenerate` gives. -/
def GateKeys [NeZero N] (q b kb t β β' : ℕ) (s : Fin N → ℕ) (z : Fin n → ℕ)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (ksk : Fin N → Fin t → Tlwe (ZMod (2 ^ q)) n) :
    Prop :=
  (∃ E : Fin n → Fin (2 * l) → Fin N → ℤ, (∀ i r j, |E i r j| ≤ β) ∧
    (∀ (i : Fin n) (r : Fin l),
      trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk i (Trgsw.rowA r)) =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (toPoly (fun j => (E i (Trgsw.rowA r) j : ZMod (2 ^ q))) -
            C ((z i * 2 ^ (q - b * (r + 1)) : ℕ) : ZMod (2 ^ q)) *
              toPoly (fun j => (s j : ZMod (2 ^ q))))) ∧
    ∀ (i : Fin n) (r : Fin l),
      trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk i (Trgsw.rowB r)) =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (toPoly (fun j => (E i (Trgsw.rowB r) j : ZMod (2 ^ q))) +
            C ((z i * 2 ^ (q - b * (r + 1)) : ℕ) : ZMod (2 ^ q)))) ∧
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
  (∀ (i : Fin n) (r : Fin l),
    trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk i (Trgsw.rowA r)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j => (E i (Trgsw.rowA r) j : ZMod (2 ^ q))) -
          C ((z i * 2 ^ (q - b * (r + 1)) : ℕ) : ZMod (2 ^ q)) *
            toPoly (fun j => (s j : ZMod (2 ^ q))))) ∧
  (∀ (i : Fin n) (r : Fin l),
    trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk i (Trgsw.rowB r)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j => (E i (Trgsw.rowB r) j : ZMod (2 ^ q))) +
          C ((z i * 2 ^ (q - b * (r + 1)) : ℕ) : ZMod (2 ^ q)))) ∧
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

private theorem nearestTick_four (raw : ℕ) :
    nearestTick 4 raw = (raw * 4 + 2 ^ 63) / 2 ^ 64 % 4 := by
  simp only [nearestTick]
  split_ifs <;> omega

private theorem tlwePhase_const (s : Fin n → ZMod (2 ^ q)) (x : ZMod (2 ^ q)) :
    tlwePhase s (⟨0, x⟩ : Tlwe (ZMod (2 ^ q)) n) = x := by
  simp [tlwePhase]

private theorem torusOf_val {q k : ℕ} (hk : k ≤ q) :
    torusOf q 1 (2 ^ k) = ((2 ^ (q - k) : ℕ) : ZMod (2 ^ q)) := by
  rw [torusOf, one_mul, Nat.pow_div hk (by norm_num)]

/-- `x < M` congruent to `y` modulo `M`, `-M ≤ y < 2 M`, is `y`, `y + M` or
`y - M`. -/
private theorem lift_mod {M : ℕ} {x : ℕ} (hx : x < M) {y : ℤ}
    (h : (x : ZMod M) = (y : ZMod M)) (hy1 : -(M : ℤ) ≤ y) (hy2 : y < 2 * M) :
    (x : ℤ) = y ∨ (x : ℤ) = y + M ∨ (x : ℤ) = y - M := by
  have h' : ((x : ℤ) : ZMod M) = (y : ZMod M) := by exact_mod_cast h
  have hm := (ZMod.intCast_eq_intCast_iff' (x : ℤ) y M).mp h'
  rw [Int.emod_eq_of_lt (by omega) (by omega)] at hm
  rcases lt_or_ge y 0 with hy | hy
  · right; left
    rw [hm, ← Int.add_emod_right, Int.emod_eq_of_lt (by omega) (by omega)]
  rcases lt_or_ge y M with hy' | hy'
  · left; rw [hm, Int.emod_eq_of_lt hy hy']
  · right; right
    have : y % M = (y - M) % M := by rw [← Int.sub_emod_right]
    rw [hm, this, Int.emod_eq_of_lt (by omega) (by omega)]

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

/-- `nearest_tick` of `widen(v)` for a `ModTorus<p + 2, Word>` value `v`. -/
private theorem nearestTick_widen {p v : ℕ} (hp : p + 2 ≤ 64) (hv : v < 2 ^ (p + 2)) :
    nearestTick 4 (v * 2 ^ (64 - (p + 2)) % 2 ^ 64) = (2 * v + 2 ^ p) / (2 * 2 ^ p) % 4 := by
  obtain ⟨w, hw⟩ : ∃ w, 64 = p + 2 + w := ⟨64 - (p + 2), by omega⟩
  rw [nearestTick_four, show 64 - (p + 2) = w by omega, hw]
  have h64 : (2 : ℕ) ^ (p + 2 + w) = 2 * 2 ^ p * 2 ^ w * 2 := by ring
  have h63 : (2 : ℕ) ^ 63 = 2 ^ p * 2 ^ w * 2 := by
    rw [show 63 = p + w + 1 by omega]; ring
  have hW : 0 < 2 ^ w := by positivity
  have hlt : v * 2 ^ w < 2 ^ (p + 2 + w) := by
    rw [pow_add]; exact Nat.mul_lt_mul_of_pos_right hv hW
  rw [Nat.mod_eq_of_lt hlt, h63, h64,
    show v * 2 ^ w * 4 + 2 ^ p * 2 ^ w * 2 = (2 * v + 2 ^ p) * 2 ^ w * 2 by ring,
    show 2 * 2 ^ p * 2 ^ w * 2 = 2 * 2 ^ p * (2 ^ w * 2) by ring,
    show (2 * v + 2 ^ p) * 2 ^ w * 2 = (2 * v + 2 ^ p) * (2 ^ w * 2) by ring,
    Nat.mul_div_mul_right _ _ (by positivity)]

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
  obtain ⟨hA, hR, hksk⟩ := hkeys
  have hsq : (fun j => ((s j : ℤ) : ZMod (2 ^ q))) = fun j => (s j : ZMod (2 ^ q)) :=
    funext fun _ => Int.cast_natCast _
  obtain ⟨φ, hφ, hround, hgb⟩ :=
    tlwePhase_gateBootstrap_err (s := fun j => (s j : ℤ)) hB hb hl hq P hP hM hm hmq
      (torusOf q 1 4) (((torusOf q 1 4).val / 2 : ℕ) : ZMod (2 ^ q)) combined z hz bk E
      (by rw [hsq]; exact hA) (by rw [hsq]; exact hR)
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
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word)
    (P : PolyMul (ZMod (2 ^ q)) N) (hK : K = 2 ^ kb) (hkb : 1 ≤ kb) (ht : kb * t ≤ q)
    (s : Fin N → ℕ) (hs : ∀ j, s j ≤ 1) (z : Fin n → ℕ) (combined : Tlwe (ZMod (2 ^ q)) n)
    (bk : Fin n → Trgsw (ZMod (2 ^ q)) N l) (E : Fin n → Fin (2 * l) → Fin N → ℤ)
    (E' : Fin N → Fin t → ℤ) (hE : ∀ i r j, |E i r j| ≤ β) (hE' : ∀ i j, |E' i j| ≤ β') :
    |gateTailErr q P word B b l K kb t s z combined bk E E'| ≤
      gateErr n N l B b q β K kb t β' s z := by
  have h1 := abs_blindRotateErr_le hB hb hl hq P (fun j => (s j : ℤ))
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
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (hw : word ≤ 64)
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
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (hw : word ≤ 64)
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
  obtain ⟨⟨E, hE, hA, hR⟩, E', hE', hksk⟩ := hkeys
  have hr := abs_gateBootstrapRound_le (N := N) hM hq hw hmq
    (tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd c1 c2)) z
  refine ⟨_, abs_gateTailErr_le hB hb hl hq P hK hkb ht s hs z
      (tlweAdd ⟨0, -torusOf q 1 8⟩ (tlweAdd c1 c2)) bk E E' hE hE',
    tlwePhase_homAnd_err hB hb hl hq hw P hP hM hm hmq s z hz bk ksk E E' ⟨hA, hR, hksk⟩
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
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (hw : word ≤ 64)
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
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (hw : word ≤ 64)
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
  obtain ⟨⟨E, hE, hA, hR⟩, E', hE', hksk⟩ := hkeys
  have hr := abs_gateBootstrapRound_le (N := N) hM hq hw hmq
    (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd c1 c2)) z
  refine ⟨_, abs_gateTailErr_le hB hb hl hq P hK hkb ht s hs z
      (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweAdd c1 c2)) bk E E' hE hE',
    tlwePhase_homOr_err hB hb hl hq hw P hP hM hm hmq s z hz bk ksk E E' ⟨hA, hR, hksk⟩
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
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (hw : word ≤ 64)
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
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (hw : word ≤ 64)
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
  obtain ⟨⟨E, hE, hA, hR⟩, E', hE', hksk⟩ := hkeys
  have hr := abs_gateBootstrapRound_le (N := N) hM hq hw hmq
    (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub c1 c2)) z
  refine ⟨_, abs_gateTailErr_le hB hb hl hq P hK hkb ht s hs z
      (tlweAdd ⟨0, torusOf q 1 8⟩ (tlweSub c1 c2)) bk E E' hE hE',
    tlwePhase_homAndNot_err hB hb hl hq hw P hP hM hm hmq s z hz bk ksk E E' ⟨hA, hR, hksk⟩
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
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (hw : word ≤ 64)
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
    (hB : B = 2 ^ b) (hb : 1 ≤ b) (hl : b * l ≤ q) (hq : q ≤ word) (hw : word ≤ 64)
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
  obtain ⟨⟨E, hE, hA, hR⟩, E', hE', hksk⟩ := hkeys
  have hr := abs_gateBootstrapRound_le (N := N) hM hq hw hmq
    (tlweAdd (tlweAdd c1 c2) (tlweAdd c1 c2)) z
  refine ⟨_, abs_gateTailErr_le hB hb hl hq P hK hkb ht s hs z
      (tlweAdd (tlweAdd c1 c2) (tlweAdd c1 c2)) bk E E' hE hE',
    tlwePhase_homXor_err hB hb hl hq hw P hP hM hm hmq s z hz bk ksk E E' ⟨hA, hR, hksk⟩
      c1 c2 x1 x2 e1 e2 hc1 hc2 ?_⟩
  set r := gateBootstrapRound (N := N) word q m (tlweAdd (tlweAdd c1 c2) (tlweAdd c1 c2)) z
  have h1 : |2 * e1 + 2 * e2 + r| ≤ 2 * |e1| + 2 * |e2| + |r| := by
    have := abs_add_le (2 * e1) (2 * e2)
    rw [abs_mul, abs_mul, abs_two] at this
    exact (abs_add_le _ _).trans (by linarith)
  have hq2 : (2 : ℤ) ^ q = 2 * 2 ^ (q - 1) := by
    rw [← pow_succ']; congr 1; omega
  linarith
/-- A TLWE whose phase under `z` is `x / 4 + err`, `x < 4`, `|err| < 1/8`, reads
as `x` through `Dial<4>`: `Dial<4>(decryptor.decrypt(ct)).index()` is `x`. With
the gate theorems, the gates' outputs read as the gate's bit while
`gateErr < 1/8`, `8 * gateErr < 2^q`. -/
theorem dialIndex_tlweDecrypt {q : ℕ} (hq2 : 2 ≤ q) (hq : q ≤ 64) (z : Fin n → ℕ)
    (c : Tlwe (ZMod (2 ^ q)) n) (x : ℕ) (hx : x < 4) (err : ℤ) (herr : 8 * |err| < 2 ^ q)
    (hc : tlwePhase (fun i => (z i : ZMod (2 ^ q))) c =
      ((x * 2 ^ (q - 2) : ℕ) : ZMod (2 ^ q)) + (err : ZMod (2 ^ q))) :
    dialIndex 4 q (tlweDecrypt (fun i => (z i : ZMod (2 ^ q))) c).val = x := by
  rw [tlweDecrypt_eq, hc]
  obtain ⟨p, rfl⟩ : ∃ p, q = p + 2 := ⟨q - 2, by omega⟩
  simp only [show p + 2 - 2 = p by omega]
  set v := (((x * 2 ^ p : ℕ) : ZMod (2 ^ (p + 2))) + (err : ZMod (2 ^ (p + 2)))).val with hv
  have hvlt : v < 2 ^ (p + 2) := ZMod.val_lt _
  have h4 : (2 : ℤ) ^ (p + 2) = 4 * 2 ^ p := by rw [pow_add]; ring
  rw [h4] at herr
  have he1 : -(2 ^ p : ℤ) < 2 * err := by linarith [neg_abs_le err]
  have he2 : 2 * err < 2 ^ p := by linarith [le_abs_self err]
  have hvy : (v : ZMod (2 ^ (p + 2))) = (((x * 2 ^ p : ℕ) + err : ℤ) : ZMod (2 ^ (p + 2))) := by
    rw [hv, ZMod.natCast_zmod_val]; push_cast; ring
  have hQ0 : (0 : ℤ) < 2 ^ p := by positivity
  have hx' : (x : ℤ) ≤ 3 := by omega
  have hcases := lift_mod hvlt hvy
    (by push_cast; rw [h4]; nlinarith) (by push_cast; rw [h4]; nlinarith)
  have hinner : nearestTick 4 (v * 2 ^ (64 - (p + 2)) % 2 ^ 64) = x := by
    rw [nearestTick_widen hq hvlt]
    have hQ : ((2 ^ p : ℕ) : ℤ) = (2 : ℤ) ^ p := by push_cast; rfl
    push_cast at hcases
    rw [h4, ← hQ] at hcases
    rw [← hQ] at he1 he2 hQ0
    generalize 2 ^ p = Q at *
    have hQ' : 0 < Q := by exact_mod_cast hQ0
    interval_cases x <;> rcases hcases with h | h | h <;>
    first
    | omega
    | exact (by rw [Nat.div_eq_of_lt_le (k := 0) (by omega) (by omega)])
    | exact (by rw [Nat.div_eq_of_lt_le (k := 1) (by omega) (by omega)])
    | exact (by rw [Nat.div_eq_of_lt_le (k := 2) (by omega) (by omega)])
    | exact (by rw [Nat.div_eq_of_lt_le (k := 3) (by omega) (by omega)])
    | exact (by rw [Nat.div_eq_of_lt_le (k := 4) (by omega) (by omega)])
    | exact (by rw [Nat.div_eq_of_lt_le (k := 5) (by omega) (by omega)])
    | exact (by rw [Nat.div_eq_of_lt_le (k := 6) (by omega) (by omega)])
    | exact (by rw [Nat.div_eq_of_lt_le (k := 7) (by omega) (by omega)])
  rw [dialIndex, hinner]
  rw [torusOf, ZMod.val_natCast, nearestTick_four]
  interval_cases x <;> norm_num
end Torqus
