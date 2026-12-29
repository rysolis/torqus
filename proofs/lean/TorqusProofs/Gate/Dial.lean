/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Leveled.Phase

/-!
# Dial

`Dial<R>` reads a torus value as the nearest of `R` ticks. A bit `x` is the
torus point `x / 4`, tick `x` of a `Dial<4>`: a TLWE whose phase is `x / 4`
plus an error below `1 / 8` decrypts to a value `Dial<4>` reads as `x`.
-/

@[expose] public section

namespace Torqus

variable {n : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare the definitions with `include/torqus/cipher/cipher.hpp` and
`include/torqus/cipher/dial.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `ModTorus<q, Word>(raw, resolution)`: `floor(raw * 2^q / resolution) mod 2^q`,
as its comment says. -/
def torusOf (q raw resolution : ℕ) : ZMod (2 ^ q) :=
  ((raw * 2 ^ q / resolution : ℕ) : ZMod (2 ^ q))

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
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

private theorem nearestTick_four (raw : ℕ) :
    nearestTick 4 raw = (raw * 4 + 2 ^ 63) / 2 ^ 64 % 4 := by
  simp only [nearestTick]
  split_ifs <;> omega

theorem torusOf_val {q k : ℕ} (hk : k ≤ q) :
    torusOf q 1 (2 ^ k) = ((2 ^ (q - k) : ℕ) : ZMod (2 ^ q)) := by
  rw [torusOf, one_mul, Nat.pow_div hk (by norm_num)]

/-- `x < M` congruent to `y` modulo `M`, `-M ≤ y < 2 M`, is `y`, `y + M` or
`y - M`. -/
theorem lift_mod {M : ℕ} {x : ℕ} (hx : x < M) {y : ℤ}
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

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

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
