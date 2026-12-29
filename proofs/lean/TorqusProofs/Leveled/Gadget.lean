/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import Mathlib

/-!
# Balanced gadget decomposition

`balanced::gadget_digit` of `GadgetRepr` and of `KeySwitch`. A `TorusWord` is a
`word`-bit unsigned integer, here a natural number reduced modulo `2^word`
wherever the C++ arithmetic can wrap. A `Torus` value `v` holds `q = QBit` bits,
and stands for `v / 2^q` on the torus.
-/

@[expose] public section

namespace Torqus

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare each definition with `include/torqus/structure/gadget/gadget_repr.hpp`
and `include/torqus/operation/leveled/key_switch.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- Digit `i` of `v` with base `B` and `l` digits, as `GadgetRepr` computes it.
The C++ returns the digit as a `uint_for_t<Torus>`, which holds a digit `d` as
`d mod 2^word`; this returns `d` itself.

```cpp
static constexpr uint32_t Bbit = std::bit_width(Params::B - 1);
size_t shift = Torus::qbit - (Bbit * (i + 1));
TorusWord round = 0;
if constexpr (Torus::qbit - (Bbit * Params::l) > 0) {
  round = TorusWord{1} << (Torus::qbit - (Bbit * Params::l) - 1);
}
TorusWord offset = 0;
for (size_t j = 0; j < Params::l; ++j) {
  offset += static_cast<TorusWord>(Params::B / 2)
            << (Torus::qbit - (Bbit * (j + 1)));
}
TorusWord w = static_cast<TorusWord>(v) + offset + round;
TorusWord digit = (w >> shift) & (Params::B - 1);
return uint_for_t<Torus>(
    static_cast<TorusWord>(digit - TorusWord{Params::B / 2}));
``` -/
def gadgetDigit (word q B l v i : ℕ) : ℤ :=
  let Bbit := (B - 1).size
  let shift := q - Bbit * (i + 1)
  let round := if q - Bbit * l > 0 then (1 <<< (q - Bbit * l - 1)) % 2 ^ word else 0
  let offset := (List.range l).foldl
    (fun offset j => (offset + ((B / 2) <<< (q - Bbit * (j + 1))) % 2 ^ word) % 2 ^ word) 0
  let w := (v + offset + round) % 2 ^ word
  let digit := (w >>> shift) &&& (B - 1)
  (digit : ℤ) - (B / 2 : ℕ)

/-- Digit `i` of `v` with base `K` and `t` digits, as `KeySwitch` computes it.
The C++ returns the digit as a `uint_for_t<Torus>`, which holds a digit `d` as
`d mod 2^word`; this returns `d` itself.

```cpp
static constexpr uint32_t Bbit = std::bit_width(Params::K - 1);
size_t shift = Torus::qbit - (Bbit * (i + 1));
TorusWord round = 0;
if constexpr (Torus::qbit > Bbit * Params::t) {
  round = TorusWord{1} << (Torus::qbit - Bbit * Params::t - 1);
}
TorusWord offset = 0;
for (size_t j = 0; j < Params::t; ++j) {
  offset += static_cast<TorusWord>(Params::K / 2)
            << (Torus::qbit - (Bbit * (j + 1)));
}
TorusWord w = static_cast<TorusWord>(v) + offset + round;
TorusWord digit = (w >> shift) & (Params::K - 1);
return uint_for_t<Torus>(
    static_cast<TorusWord>(digit - TorusWord{Params::K / 2}));
``` -/
def keySwitchDigit (word q K t v i : ℕ) : ℤ :=
  let Bbit := (K - 1).size
  let shift := q - Bbit * (i + 1)
  let round := if q > Bbit * t then (1 <<< (q - Bbit * t - 1)) % 2 ^ word else 0
  let offset := (List.range t).foldl
    (fun offset j => (offset + ((K / 2) <<< (q - Bbit * (j + 1))) % 2 ^ word) % 2 ^ word) 0
  let w := (v + offset + round) % 2 ^ word
  let digit := (w >>> shift) &&& (K - 1)
  (digit : ℤ) - (K / 2 : ℕ)

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: specification

The objects the results are stated in. Check each against its docstring.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- A gadget of base `B = 2^b` (`b ≥ 1`) and `l` digits, the digits within a
Torus of `q` bits held in a `word`-bit word. -/
structure GadgetParams (word q B b l : ℕ) : Prop where
  base_eq : B = 2 ^ b
  one_le_bits : 1 ≤ b
  digits_le : b * l ≤ q
  q_le_word : q ≤ word

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Checked by Lean; nothing above or in the results depends on reading them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

theorem size_two_pow_sub_one {b : ℕ} (hb : 1 ≤ b) : (2 ^ b - 1).size = b := by
  apply le_antisymm
  · rw [Nat.size_le]; have := Nat.one_le_two_pow (n := b); omega
  · obtain ⟨c, rfl⟩ : ∃ c, b = c + 1 := ⟨b - 1, by omega⟩
    rw [Nat.succ_le_iff, Nat.lt_size]
    have : 2 ^ c + 1 ≤ 2 ^ (c + 1) := by
      rw [pow_succ]; have := Nat.one_le_two_pow (n := c); omega
    omega

private theorem two_pow_div_two {b : ℕ} (hb : 1 ≤ b) : 2 ^ b / 2 = 2 ^ (b - 1) := by
  obtain ⟨c, rfl⟩ : ∃ c, b = c + 1 := ⟨b - 1, by omega⟩
  simp [pow_succ]

private theorem foldl_mod (M : ℕ) (f : ℕ → ℕ) (L : List ℕ) (a : ℕ) :
    L.foldl (fun acc j => (acc + f j % M) % M) (a % M) = (a + (L.map f).sum) % M := by
  induction L generalizing a with
  | nil => simp
  | cons j L ih =>
    simp only [List.foldl_cons, List.map_cons, List.sum_cons]
    rw [Nat.mod_add_mod, Nat.add_mod_mod, ih, add_assoc]

private theorem sum_digits (X b : ℕ) : ∀ l : ℕ,
    ∑ k ∈ Finset.range l, (X / 2 ^ (b * k) % 2 ^ b) * 2 ^ (b * k) = X % 2 ^ (b * l)
  | 0 => by simp [Nat.mod_one]
  | l + 1 => by
    rw [Finset.sum_range_succ, sum_digits X b l, mul_add, mul_one, pow_add, Nat.mod_mul]
    ring

private theorem sum_raw (X q b l : ℕ) (hl : b * l ≤ q) :
    ∑ i ∈ Finset.range l, X / 2 ^ (q - b * (i + 1)) % 2 ^ b * 2 ^ (q - b * (i + 1)) =
      2 ^ (q - b * l) * (X / 2 ^ (q - b * l) % 2 ^ (b * l)) := by
  rw [← sum_digits, Finset.mul_sum, ← Finset.sum_range_reflect]
  refine Finset.sum_congr rfl fun i hi => ?_
  rw [Finset.mem_range] at hi
  have hs : q - b * (l - 1 - i + 1) = (q - b * l) + b * i := by
    have h1 : b * i ≤ b * l := Nat.mul_le_mul_left b (by omega)
    have h2 : b * (l - 1 - i + 1) = b * l - b * i := by
      rw [← Nat.mul_sub]; congr 1; omega
    omega
  rw [hs, pow_add, Nat.div_div_eq_div_mul]
  ring

/-- The offset the C++ adds, before it wraps. -/
private def offT (q b l : ℕ) : ℕ := ∑ j ∈ Finset.range l, 2 ^ (b - 1) * 2 ^ (q - b * (j + 1))

/-- Half of the weight of the last digit, when there are bits below it. -/
private def rnd (r : ℕ) : ℕ := if 0 < r then 2 ^ (r - 1) else 0

private theorem offset_eq (word q b l : ℕ) (hb : 1 ≤ b) :
    (List.range l).foldl (fun offset j =>
      (offset + (2 ^ b / 2 * 2 ^ (q - b * (j + 1))) % 2 ^ word) % 2 ^ word) 0 =
      offT q b l % 2 ^ word := by
  rw [← Nat.zero_mod (2 ^ word), foldl_mod, zero_add, two_pow_div_two hb]
  rfl

private theorem gadgetDigit_eq {word q B b l : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b)
    (hl : b * l ≤ q) (hq : q ≤ word) (v i : ℕ) :
    gadgetDigit word q B l v i =
      (((v + offT q b l + rnd (q - b * l)) % 2 ^ word / 2 ^ (q - b * (i + 1)) % 2 ^ b : ℕ) : ℤ)
        - 2 ^ (b - 1) := by
  subst hB
  have hr : (if q - b * l > 0 then 2 ^ (q - b * l - 1) % 2 ^ word else 0) =
      rnd (q - b * l) := by
    unfold rnd
    split_ifs with h
    · exact Nat.mod_eq_of_lt (Nat.pow_lt_pow_right (by norm_num) (by omega))
    · rfl
  unfold gadgetDigit
  simp only [size_two_pow_sub_one hb, Nat.shiftLeft_eq, Nat.shiftRight_eq_div_pow,
    Nat.and_two_pow_sub_one_eq_mod, one_mul, hr, offset_eq word q b l hb]
  rw [two_pow_div_two hb, Nat.add_right_comm v, Nat.add_mod_mod, Nat.add_right_comm v]
  push_cast
  rfl

private theorem keySwitchDigit_eq_gadgetDigit (word q K t v i : ℕ) :
    keySwitchDigit word q K t v i = gadgetDigit word q K t v i := by
  unfold keySwitchDigit gadgetDigit
  simp only [gt_iff_lt, Nat.sub_pos_iff_lt]

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement, down to its `:= by`; the proofs are checked by Lean.

A digit `d` in `[-B/2, B/2)` is `-B ≤ 2 * d < B`. Dividing the congruence by
`2^q` puts it on the torus: the digits, weighted `1/B, 1/B^2, …, 1/B^l`, give
`v / 2^q` up to `e / 2^q`, and `2 * |e| ≤ 2^(q - b * l)` is
`|e / 2^q| ≤ 1 / (2 * B^l)`, the `ε` of the noise analysis.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- Every digit of `GadgetRepr` is in `[-B/2, B/2)`. -/
theorem gadgetDigit_mem {word q B b l : ℕ} (hG : GadgetParams word q B b l) (v i : ℕ) :
    -(B : ℤ) ≤ 2 * gadgetDigit word q B l v i ∧ 2 * gadgetDigit word q B l v i < B := by
  obtain ⟨hB, hb, hl, hq⟩ := id hG
  rw [gadgetDigit_eq hB hb hl hq]
  have hlt := Nat.mod_lt
    ((v + offT q b l + rnd (q - b * l)) % 2 ^ word / 2 ^ (q - b * (i + 1))) (Nat.two_pow_pos b)
  have h2 : (2 : ℤ) ^ b = 2 * 2 ^ (b - 1) := by
    rw [← pow_succ']; congr 1; omega
  subst hB
  generalize ((v + offT q b l + rnd (q - b * l)) % 2 ^ word / 2 ^ (q - b * (i + 1)) % 2 ^ b) = x
    at *
  have : (x : ℤ) < 2 ^ b := by exact_mod_cast hlt
  push_cast
  constructor <;> linarith

/-- The digits of `GadgetRepr`, weighted `2^(q - b * (i + 1))`, give `v` modulo
`2^q` up to an `e` with `2 * |e| ≤ 2^(q - b * l)`. -/
theorem gadgetDigit_reconstruct {word q B b l : ℕ} (hG : GadgetParams word q B b l) (v : ℕ) :
    ∃ e : ℤ, 2 * |e| ≤ 2 ^ (q - b * l) ∧
      ∑ i ∈ Finset.range l, gadgetDigit word q B l v i * 2 ^ (q - b * (i + 1)) ≡ v + e
        [ZMOD 2 ^ q] := by
  obtain ⟨hB, hb, hl, hq⟩ := id hG
  set r := q - b * l with hr
  set Y := v + offT q b l + rnd r with hY
  set X := Y % 2 ^ word with hX
  simp only [gadgetDigit_eq hB hb hl hq, sub_mul, Finset.sum_sub_distrib]
  have hoff : ∑ i ∈ Finset.range l, (2 : ℤ) ^ (b - 1) * 2 ^ (q - b * (i + 1)) =
      (offT q b l : ℤ) := by
    simp [offT]
  have hsum : ∑ i ∈ Finset.range l,
      ((X / 2 ^ (q - b * (i + 1)) % 2 ^ b : ℕ) : ℤ) * 2 ^ (q - b * (i + 1)) =
      ((2 ^ r * (X / 2 ^ r % 2 ^ (b * l)) : ℕ) : ℤ) := by
    rw [← sum_raw X q b l hl]; push_cast; rfl
  rw [hoff, hsum]
  refine ⟨rnd r - (X % 2 ^ r : ℕ), ?_, ?_⟩
  · have hm : X % 2 ^ r < 2 ^ r := Nat.mod_lt X (Nat.two_pow_pos r)
    generalize X % 2 ^ r = m at hm ⊢
    have hm2 : (m : ℤ) < 2 ^ r := by exact_mod_cast hm
    have hm3 : (0 : ℤ) ≤ m := Nat.cast_nonneg m
    have key : -(2 : ℤ) ^ r ≤ 2 * ((rnd r : ℤ) - m) ∧ 2 * ((rnd r : ℤ) - m) ≤ 2 ^ r := by
      unfold rnd
      split_ifs with h
      · have h2 : (2 : ℤ) ^ r = 2 * 2 ^ (r - 1) := by rw [← pow_succ']; congr 1; omega
        push_cast
        constructor <;> linarith
      · have h0 : r = 0 := by omega
        rw [h0] at hm2 ⊢
        push_cast
        constructor <;> linarith
    rcases abs_cases ((rnd r : ℤ) - m) with h | h <;> rw [h.1] <;> linarith [key.1, key.2]
  · have hq' : 2 ^ r * 2 ^ (b * l) = 2 ^ q := by rw [← pow_add]; congr 1; omega
    have hw : 2 ^ word = 2 ^ q * 2 ^ (word - q) := by rw [← pow_add]; congr 1; omega
    have e1 : (2 : ℤ) ^ r * ((X / 2 ^ r : ℕ) : ℤ) + ((X % 2 ^ r : ℕ) : ℤ) = (X : ℤ) := by
      exact_mod_cast Nat.div_add_mod X (2 ^ r)
    have e2 : (2 : ℤ) ^ (b * l) * ((X / 2 ^ r / 2 ^ (b * l) : ℕ) : ℤ) +
        ((X / 2 ^ r % 2 ^ (b * l) : ℕ) : ℤ) = ((X / 2 ^ r : ℕ) : ℤ) := by
      exact_mod_cast Nat.div_add_mod (X / 2 ^ r) (2 ^ (b * l))
    have e3 : (2 : ℤ) ^ word * ((Y / 2 ^ word : ℕ) : ℤ) + (X : ℤ) = (Y : ℤ) := by
      exact_mod_cast Nat.div_add_mod Y (2 ^ word)
    have hq'' : (2 : ℤ) ^ r * 2 ^ (b * l) = 2 ^ q := by exact_mod_cast hq'
    have hw' : (2 : ℤ) ^ word = 2 ^ q * 2 ^ (word - q) := by exact_mod_cast hw
    have hY' : (Y : ℤ) = v + offT q b l + rnd r := by simp [hY]
    rw [Int.modEq_iff_dvd]
    refine ⟨2 ^ (word - q) * (Y / 2 ^ word : ℕ) + (X / 2 ^ r / 2 ^ (b * l) : ℕ), ?_⟩
    simp only [Nat.cast_mul, Nat.cast_pow, Nat.cast_ofNat]
    linear_combination (-1 : ℤ) * hY' - e3 - e1 - (2 : ℤ) ^ r * e2 +
      ((X / 2 ^ r / 2 ^ (b * l) : ℕ) : ℤ) * hq'' + ((Y / 2 ^ word : ℕ) : ℤ) * hw'

/-- Every digit of `KeySwitch` is in `[-K/2, K/2)`. -/
theorem keySwitchDigit_mem {word q K b t : ℕ} (hG : GadgetParams word q K b t) (v i : ℕ) :
    -(K : ℤ) ≤ 2 * keySwitchDigit word q K t v i ∧ 2 * keySwitchDigit word q K t v i < K := by
  obtain ⟨hK, hb, ht, hq⟩ := hG
  rw [keySwitchDigit_eq_gadgetDigit]
  exact gadgetDigit_mem ⟨hK, hb, ht, hq⟩ v i

/-- The digits of `KeySwitch`, weighted `2^(q - b * (i + 1))`, give `v` modulo
`2^q` up to an `e` with `2 * |e| ≤ 2^(q - b * t)`. -/
theorem keySwitchDigit_reconstruct {word q K b t : ℕ} (hG : GadgetParams word q K b t) (v : ℕ) :
    ∃ e : ℤ, 2 * |e| ≤ 2 ^ (q - b * t) ∧
      ∑ i ∈ Finset.range t, keySwitchDigit word q K t v i * 2 ^ (q - b * (i + 1)) ≡ v + e
        [ZMOD 2 ^ q] := by
  obtain ⟨hK, hb, ht, hq⟩ := hG
  simp only [keySwitchDigit_eq_gadgetDigit]
  exact gadgetDigit_reconstruct ⟨hK, hb, ht, hq⟩ v

/-- The rounding error of the digits of `v`: the digits, weighted
`2^(q - b * (i + 1))`, minus `v`, modulo `2^q`, as the representative nearest
`0` (`ZMod.valMinAbs`). `gadgetDigit_reconstruct`'s `e` is this. -/
def gadgetDigitRound (word q B b l v : ℕ) : ℤ :=
  ((∑ i ∈ Finset.range l, gadgetDigit word q B l v i * 2 ^ (q - b * (i + 1)) - v : ℤ) :
    ZMod (2 ^ q)).valMinAbs

/-- `keySwitchDigit`'s rounding error, as `gadgetDigitRound`. -/
def keySwitchDigitRound (word q K b t v : ℕ) : ℤ :=
  ((∑ i ∈ Finset.range t, keySwitchDigit word q K t v i * 2 ^ (q - b * (i + 1)) - v : ℤ) :
    ZMod (2 ^ q)).valMinAbs

/-- The digits of `v`, weighted `2^(q - b * (i + 1))`, are `v + gadgetDigitRound v`
modulo `2^q`. -/
theorem gadgetDigitRound_spec (word q B b l v : ℕ) :
    ∑ i ∈ Finset.range l, gadgetDigit word q B l v i * 2 ^ (q - b * (i + 1)) ≡
      v + gadgetDigitRound word q B b l v [ZMOD 2 ^ q] := by
  have h : ((∑ i ∈ Finset.range l, gadgetDigit word q B l v i * 2 ^ (q - b * (i + 1)) : ℤ) :
      ZMod (2 ^ q)) = ((v + gadgetDigitRound word q B b l v : ℤ) : ZMod (2 ^ q)) := by
    rw [gadgetDigitRound]
    push_cast
    ring
  have := (ZMod.intCast_eq_intCast_iff (c := 2 ^ q) _ _).mp h
  exact_mod_cast this

/-- `2 * |gadgetDigitRound v| ≤ 2^(q - b * l)`. -/
theorem gadgetDigitRound_abs {word q B b l : ℕ} (hG : GadgetParams word q B b l)
    (v : ℕ) : 2 * |gadgetDigitRound word q B b l v| ≤ 2 ^ (q - b * l) := by
  obtain ⟨e, he, hc⟩ := gadgetDigit_reconstruct hG v
  have hz : ((∑ i ∈ Finset.range l, gadgetDigit word q B l v i * 2 ^ (q - b * (i + 1)) - v : ℤ) :
      ZMod (2 ^ q)) = (e : ZMod (2 ^ q)) := by
    rw [ZMod.intCast_eq_intCast_iff']
    have := Int.ModEq.sub_right (v : ℤ) hc
    simp only [add_sub_cancel_left] at this
    exact_mod_cast this
  rw [gadgetDigitRound, hz]
  have hpos : (2 : ℤ) ^ (q - b * l) ≤ 2 ^ q := pow_le_pow_right₀ (by norm_num) (Nat.sub_le _ _)
  by_cases h : 2 * |e| < 2 ^ q
  · rw [(ZMod.valMinAbs_spec _ e).mpr ⟨rfl, ?_⟩]
    · exact he
    · have h2 := abs_lt.mp (show |2 * e| < 2 ^ q by rw [abs_mul]; simpa using h)
      push_cast
      constructor <;> linarith [h2.1, h2.2]
  · have hm := (e : ZMod (2 ^ q)).valMinAbs_mem_Ioc
    push_cast at hm
    have heq : (2 : ℤ) ^ (q - b * l) = 2 ^ q := le_antisymm hpos (by linarith)
    rw [heq]
    rcases abs_cases ((e : ZMod (2 ^ q)).valMinAbs) with h' | h' <;> rw [h'.1] <;>
      linarith [hm.1, hm.2]

/-- `keySwitchDigit`'s digits of `v` are `v + keySwitchDigitRound v` modulo `2^q`. -/
theorem keySwitchDigitRound_spec (word q K b t v : ℕ) :
    ∑ i ∈ Finset.range t, keySwitchDigit word q K t v i * 2 ^ (q - b * (i + 1)) ≡
      v + keySwitchDigitRound word q K b t v [ZMOD 2 ^ q] := by
  simp only [keySwitchDigitRound, keySwitchDigit_eq_gadgetDigit]
  exact gadgetDigitRound_spec word q K b t v

/-- `2 * |keySwitchDigitRound v| ≤ 2^(q - b * t)`. -/
theorem keySwitchDigitRound_abs {word q K b t : ℕ} (hG : GadgetParams word q K b t)
    (v : ℕ) : 2 * |keySwitchDigitRound word q K b t v| ≤ 2 ^ (q - b * t) := by
  obtain ⟨hK, hb, ht, hq⟩ := hG
  simp only [keySwitchDigitRound, keySwitchDigit_eq_gadgetDigit]
  exact gadgetDigitRound_abs ⟨hK, hb, ht, hq⟩ v

end Torqus

end
