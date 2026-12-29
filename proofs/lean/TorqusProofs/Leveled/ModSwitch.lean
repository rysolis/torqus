/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import Mathlib

/-!
# `mod_switch`

The `mod_switch` that `GateBootstrap` calls on a `ModTorus<QBit, Word>`, from
`2^QBit` to `M`, and the one `KeySwitch` calls from one `ModTorus` to another.
Each rescales `v / 2^q` on the torus to `2^m`: exactly when it widens, and
rounded to nearest, within half a step of `2^m`, when it narrows.
-/

@[expose] public section

namespace Torqus

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare each definition with `include/torqus/math/modswitch.hpp`,
`include/torqus/operation/bootstrap/gate_bootstrap.hpp` and
`include/torqus/primitive/torus.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `mod_switch<M>(t)` for a `ModInt<N, Word>` `t` with value `v`, `word` the
width of `Word`: the value of the `ModInt<M>` it returns. `ModInt<M>` reduces
the `uint64_t` it is made from modulo `M`.

```cpp
constexpr uint64_t n_bits =
    N == 0 ? static_cast<uint64_t>(std::numeric_limits<Word>::digits)
           : std::bit_width(N - 1);
constexpr uint64_t m_bits = std::bit_width(M - 1);

const uint64_t raw = static_cast<uint64_t>(t.value());

if constexpr (m_bits >= n_bits) {
  return ModInt<M>(raw << (m_bits - n_bits));
} else {
  constexpr uint64_t drop = n_bits - m_bits;
  constexpr uint64_t half = uint64_t{1} << (drop - 1);
  return ModInt<M>((raw + half) >> drop);
}
``` -/
def modSwitch (word N M v : ℕ) : ℕ :=
  let nBits := if N = 0 then word else (N - 1).size
  let mBits := (M - 1).size
  let raw := v
  if mBits ≥ nBits then (raw <<< (mBits - nBits)) % 2 ^ 64 % M
  else
    let drop := nBits - mBits
    let half := 1 <<< (drop - 1)
    (((raw + half) % 2 ^ 64) >>> drop) % M

/-- `mod_switch<M>(t)` for a `ModTorus<QBit, Word>` `t` with value `v`, `q` being
`QBit` and `word` the width of `Word` (`gate_bootstrap.hpp`). `ModInt<N, Word>`
holds `t.value()` modulo `N`, or as it is when `N` is `0`.

```cpp
constexpr uint64_t N = QBit == std::numeric_limits<Word>::digits
                           ? uint64_t{0}
                           : uint64_t{1} << QBit;
return mod_switch<M>(ModInt<N, Word>(t.value()));
``` -/
def modSwitchTorus (word q M v : ℕ) : ℕ :=
  let N := if q = word then 0 else 1 <<< q
  modSwitch word N M (if N = 0 then v % 2 ^ word else v % N)

/-- `mod_switch<DstModTorus>(t)` for a `ModTorus<srcQ>` `t` with value `v`, to a
`ModTorus<dstQ, DstWord>`, `dstWord` the width of `DstWord`
(`torqus/primitive/torus.hpp`): the value of the `ModTorus` it returns. Its
constructor masks the `DstWord` it is given with `mask()`.

```cpp
const uint64_t raw = static_cast<uint64_t>(t.value());

if constexpr (DstQBit >= SrcQBit) {
  return DstModTorus(static_cast<DstWord>(raw << (DstQBit - SrcQBit)));
} else {
  constexpr uint32_t drop = SrcQBit - DstQBit;
  constexpr uint64_t half = uint64_t{1} << (drop - 1);
  return DstModTorus(static_cast<DstWord>((raw + half) >> drop));
}

static constexpr raw_value_type mask() noexcept {
  return std::numeric_limits<raw_value_type>::max() >>
         (std::numeric_limits<raw_value_type>::digits - qbit);
}
``` -/
def modSwitchTorusTorus (dstWord dstQ srcQ v : ℕ) : ℕ :=
  let raw := v
  let x :=
    if dstQ ≥ srcQ then (raw <<< (dstQ - srcQ)) % 2 ^ 64
    else
      let drop := srcQ - dstQ
      let half := 1 <<< (drop - 1)
      ((raw + half) % 2 ^ 64) >>> drop
  (x % 2 ^ dstWord) &&& ((2 ^ dstWord - 1) >>> (dstWord - dstQ))

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

private theorem size_two_pow_sub_one (b : ℕ) : (2 ^ b - 1).size = b := by
  apply le_antisymm
  · rw [Nat.size_le]; have := Nat.one_le_two_pow (n := b); omega
  · rcases b with _ | b
    · simp
    · rw [Nat.succ_le_iff, Nat.lt_size]
      have : 2 ^ (b + 1) = 2 * 2 ^ b := by ring
      have := Nat.one_le_two_pow (n := b)
      omega

/-- `mask()` is `2^q - 1`. -/
private theorem mask_eq {w q : ℕ} (hq : q ≤ w) : (2 ^ w - 1) >>> (w - q) = 2 ^ q - 1 := by
  rw [Nat.shiftRight_eq_div_pow]
  have hw : 2 ^ w = 2 ^ q * 2 ^ (w - q) := by rw [← pow_add]; congr 1; omega
  have h1 := Nat.one_le_two_pow (n := q)
  have h2 := Nat.one_le_two_pow (n := w - q)
  apply Nat.div_eq_of_lt_le
  · rw [Nat.sub_mul, one_mul, ← hw]; exact Nat.sub_le_sub_left h2 _
  · rw [Nat.sub_add_cancel h1, ← hw]; exact Nat.sub_lt (Nat.two_pow_pos w) Nat.one_pos

/-- Rounding `raw` to a multiple of `2^d`, by adding half of it and dropping `d`
bits in a `W`-bit word, then reducing modulo `2^m`, moves it by at most half of
`2^d`, modulo `2^(d + m)`. -/
private theorem round_core (raw d m W : ℕ) (hd : 1 ≤ d) (hW : d + m ≤ W) :
    ∃ e : ℤ, 2 * |e| ≤ 2 ^ d ∧
      (((raw + 2 ^ (d - 1)) % 2 ^ W / 2 ^ d % 2 ^ m : ℕ) : ℤ) * 2 ^ d ≡ raw + e
        [ZMOD 2 ^ (d + m)] := by
  set y := raw + 2 ^ (d - 1) with hy
  have hW' : 2 ^ W = 2 ^ d * 2 ^ (W - d) := by rw [← pow_add]; congr 1; omega
  have hA : y % 2 ^ W / 2 ^ d % 2 ^ m = y / 2 ^ d % 2 ^ m := by
    rw [hW', Nat.mod_mul_right_div_self,
      Nat.mod_mod_of_dvd _ (Nat.pow_dvd_pow 2 (by omega))]
  have hhalf : (2 : ℤ) * 2 ^ (d - 1) = 2 ^ d := by
    rw [← pow_succ']; congr 1; omega
  have hlt : ((y % 2 ^ d : ℕ) : ℤ) < 2 ^ d := by
    exact_mod_cast Nat.mod_lt y (Nat.two_pow_pos d)
  have hnn : (0 : ℤ) ≤ ((y % 2 ^ d : ℕ) : ℤ) := by positivity
  refine ⟨(2 ^ (d - 1) : ℤ) - (y % 2 ^ d : ℕ), ?_, ?_⟩
  · have : |(2 ^ (d - 1) : ℤ) - (y % 2 ^ d : ℕ)| ≤ 2 ^ (d - 1) :=
      abs_le.mpr ⟨by linarith, by linarith⟩
    linarith
  · rw [hA]
    have hB : ((y / 2 ^ d % 2 ^ m : ℕ) : ℤ) * 2 ^ d ≡ ((y / 2 ^ d : ℕ) : ℤ) * 2 ^ d
        [ZMOD 2 ^ (d + m)] := by
      have h : ((y / 2 ^ d % 2 ^ m : ℕ) : ℤ) ≡ ((y / 2 ^ d : ℕ) : ℤ) [ZMOD 2 ^ m] := by
        rw [Int.ModEq]; push_cast; exact Int.emod_emod_of_dvd _ (dvd_refl _)
      have := h.mul_right' (c := 2 ^ d)
      rwa [← pow_add, add_comm] at this
    refine hB.trans ?_
    have hC : ((y / 2 ^ d : ℕ) : ℤ) * 2 ^ d + ((y % 2 ^ d : ℕ) : ℤ) = y := by
      have := Nat.div_add_mod y (2 ^ d); rw [mul_comm] at this; exact_mod_cast this
    have hy' : (y : ℤ) = raw + 2 ^ (d - 1) := by rw [hy]; push_cast; ring
    have hE : ((y / 2 ^ d : ℕ) : ℤ) * 2 ^ d = raw + (2 ^ (d - 1) - (y % 2 ^ d : ℕ)) := by
      linarith
    rw [hE]

private theorem modSwitchTorus_eq {word q m v : ℕ} (hq : q ≤ word) (hv : v < 2 ^ q) :
    modSwitchTorus word q (2 ^ m) v =
      if m ≥ q then v * 2 ^ (m - q) % 2 ^ 64 % 2 ^ m
      else (v + 2 ^ (q - m - 1)) % 2 ^ 64 / 2 ^ (q - m) % 2 ^ m := by
  have hv' : v < 2 ^ word := lt_of_lt_of_le hv (Nat.pow_le_pow_right (by norm_num) hq)
  simp only [modSwitchTorus, modSwitch, size_two_pow_sub_one, Nat.shiftLeft_eq,
    Nat.shiftRight_eq_div_pow, one_mul]
  by_cases hqw : q = word
  · subst hqw
    simp [Nat.mod_eq_of_lt hv]
  · simp [hqw, size_two_pow_sub_one, Nat.mod_eq_of_lt hv]

private theorem modSwitchTorusTorus_eq {dstWord dstQ srcQ v : ℕ} (hd : dstQ ≤ dstWord) :
    modSwitchTorusTorus dstWord dstQ srcQ v =
      if dstQ ≥ srcQ then v * 2 ^ (dstQ - srcQ) % 2 ^ 64 % 2 ^ dstQ
      else (v + 2 ^ (srcQ - dstQ - 1)) % 2 ^ 64 / 2 ^ (srcQ - dstQ) % 2 ^ dstQ := by
  simp only [modSwitchTorusTorus, mask_eq hd, Nat.and_two_pow_sub_one_eq_mod,
    Nat.mod_mod_of_dvd _ (Nat.pow_dvd_pow 2 hd), Nat.shiftLeft_eq,
    Nat.shiftRight_eq_div_pow, one_mul]
  split_ifs <;> rfl

private theorem widen_core {v q m : ℕ} (hm : m ≤ 64) (h : q ≤ m) (hv : v < 2 ^ q) :
    v * 2 ^ (m - q) % 2 ^ 64 % 2 ^ m = v * 2 ^ (m - q) := by
  have hlt : v * 2 ^ (m - q) < 2 ^ m := by
    calc v * 2 ^ (m - q) < 2 ^ q * 2 ^ (m - q) :=
          Nat.mul_lt_mul_of_pos_right hv (Nat.two_pow_pos _)
      _ = 2 ^ m := by rw [← pow_add]; congr 1; omega
  have hle : 2 ^ m ≤ 2 ^ 64 := Nat.pow_le_pow_right (by norm_num) hm
  rw [Nat.mod_eq_of_lt (lt_of_lt_of_le hlt hle), Nat.mod_eq_of_lt hlt]

/-- An `x` congruent to an `e` with `2 * |e| ≤ 2^r ≤ 2^q` has a representative
nearest `0` of at most the same size. -/
private theorem two_abs_valMinAbs_le {q r : ℕ} (hr : r ≤ q) {x e : ℤ} (he : 2 * |e| ≤ 2 ^ r)
    (hc : x ≡ e [ZMOD 2 ^ q]) : 2 * |((x : ZMod (2 ^ q))).valMinAbs| ≤ 2 ^ r := by
  have hz : (x : ZMod (2 ^ q)) = (e : ZMod (2 ^ q)) := by
    rw [ZMod.intCast_eq_intCast_iff']
    exact_mod_cast hc
  rw [hz]
  have hpos : (2 : ℤ) ^ r ≤ 2 ^ q := pow_le_pow_right₀ (by norm_num) hr
  by_cases h : 2 * |e| < 2 ^ q
  · rw [(ZMod.valMinAbs_spec _ e).mpr ⟨rfl, ?_⟩]
    · exact he
    · have h2 := abs_lt.mp (show |2 * e| < 2 ^ q by rw [abs_mul]; simpa using h)
      push_cast
      constructor <;> linarith [h2.1, h2.2]
  · have hm := (e : ZMod (2 ^ q)).valMinAbs_mem_Ioc
    push_cast at hm
    have heq : (2 : ℤ) ^ r = 2 ^ q := le_antisymm hpos (by linarith)
    rw [heq]
    rcases abs_cases ((e : ZMod (2 ^ q)).valMinAbs) with h' | h' <;> rw [h'.1] <;>
      linarith [hm.1, hm.2]

private theorem modEq_valMinAbs {q : ℕ} (x : ℤ) :
    x ≡ ((x : ZMod (2 ^ q))).valMinAbs [ZMOD 2 ^ q] := by
  have := (ZMod.intCast_eq_intCast_iff (c := 2 ^ q) x ((x : ZMod (2 ^ q))).valMinAbs).mp
    (by rw [ZMod.coe_valMinAbs])
  exact_mod_cast this

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- Widening `v / 2^q` to `M = 2^m` is exact: `mod_switch` returns
`v * 2^(m - q)`. -/
theorem modSwitchTorus_widen {word q m v : ℕ} (hq : q ≤ word) (hm : m < 64) (h : q ≤ m)
    (hv : v < 2 ^ q) :
    modSwitchTorus word q (2 ^ m) v = v * 2 ^ (m - q) := by
  rw [modSwitchTorus_eq hq hv, ite_eq_left_of_eq_true _ _ (eq_true h), widen_core (by omega) h hv]

/-- Narrowing `v / 2^q` to `M = 2^m` rounds to nearest: `mod_switch` returns an
`r` with `r * 2^(q - m) = v + e` modulo `2^q`, for an `e` with
`2 * |e| ≤ 2^(q - m)`, so that `r / 2^m` is `v / 2^q` up to `1 / (2 * 2^m)` on the
torus. -/
theorem modSwitchTorus_round {word q m v : ℕ} (hq : q ≤ word) (hw : word ≤ 64) (h : m < q)
    (hv : v < 2 ^ q) :
    ∃ e : ℤ, 2 * |e| ≤ 2 ^ (q - m) ∧
      (modSwitchTorus word q (2 ^ m) v : ℤ) * 2 ^ (q - m) ≡ v + e [ZMOD 2 ^ q] := by
  rw [modSwitchTorus_eq hq hv, ite_eq_right_of_eq_false _ _ (eq_false (by omega))]
  have := round_core v (q - m) m 64 (by omega) (by omega)
  rwa [show q - m + m = q by omega] at this

/-- Widening a `ModTorus<srcQ>` value `v` to a `ModTorus<dstQ>` is exact:
`mod_switch` returns `v * 2^(dstQ - srcQ)`. -/
theorem modSwitchTorusTorus_widen {dstWord dstQ srcQ v : ℕ} (hd : dstQ ≤ dstWord)
    (hq : dstQ ≤ 64) (h : srcQ ≤ dstQ) (hv : v < 2 ^ srcQ) :
    modSwitchTorusTorus dstWord dstQ srcQ v = v * 2 ^ (dstQ - srcQ) := by
  rw [modSwitchTorusTorus_eq hd, ite_eq_left_of_eq_true _ _ (eq_true h), widen_core (by omega) h hv]

/-- Narrowing a `ModTorus<srcQ>` value `v` to a `ModTorus<dstQ>` rounds to
nearest: `mod_switch` returns an `r` with `r * 2^(srcQ - dstQ) = v + e` modulo
`2^srcQ`, for an `e` with `2 * |e| ≤ 2^(srcQ - dstQ)`. -/
theorem modSwitchTorusTorus_round {dstWord dstQ srcQ v : ℕ} (hd : dstQ ≤ dstWord)
    (hs : srcQ ≤ 64) (h : dstQ < srcQ) :
    ∃ e : ℤ, 2 * |e| ≤ 2 ^ (srcQ - dstQ) ∧
      (modSwitchTorusTorus dstWord dstQ srcQ v : ℤ) * 2 ^ (srcQ - dstQ) ≡ v + e
        [ZMOD 2 ^ srcQ] := by
  rw [modSwitchTorusTorus_eq hd, ite_eq_right_of_eq_false _ _ (eq_false (by omega))]
  have := round_core v (srcQ - dstQ) dstQ 64 (by omega) (by omega)
  rwa [show srcQ - dstQ + dstQ = srcQ by omega] at this

/-- `mod_switch<M>`'s rounding error at `v / 2^q`, `M = 2^m`: the result,
weighted `2^(q - m)`, minus `v`, modulo `2^q`, as the representative nearest
`0` (`ZMod.valMinAbs`). `modSwitchTorus_round`'s `e` is this. -/
def modSwitchTorusRound (word q M m v : ℕ) : ℤ :=
  (((modSwitchTorus word q M v : ℤ) * 2 ^ (q - m) - v : ℤ) : ZMod (2 ^ q)).valMinAbs

/-- `mod_switch<DstTorus>`'s rounding error at a `ModTorus<srcQ>` value `v`, as
`modSwitchTorusRound`. `modSwitchTorusTorus_round`'s `e` is this. -/
def modSwitchTorusTorusRound (dstWord dstQ srcQ v : ℕ) : ℤ :=
  (((modSwitchTorusTorus dstWord dstQ srcQ v : ℤ) * 2 ^ (srcQ - dstQ) - v : ℤ) :
    ZMod (2 ^ srcQ)).valMinAbs

/-- `mod_switch<M>` of `v`, weighted `2^(q - m)`, is `v + modSwitchTorusRound v`
modulo `2^q`. -/
theorem modSwitchTorusRound_spec (word q M m v : ℕ) :
    (modSwitchTorus word q M v : ℤ) * 2 ^ (q - m) ≡ v + modSwitchTorusRound word q M m v
      [ZMOD 2 ^ q] := by
  have := (modEq_valMinAbs (q := q)
    ((modSwitchTorus word q M v : ℤ) * 2 ^ (q - m) - v)).add_left (v : ℤ)
  rw [modSwitchTorusRound]
  simpa using this

/-- Narrowing to `M = 2^m`, `2 * |modSwitchTorusRound v| ≤ 2^(q - m)`. -/
theorem modSwitchTorusRound_abs {word q M m v : ℕ} (hM : M = 2 ^ m) (hq : q ≤ word)
    (hw : word ≤ 64) (h : m < q) (hv : v < 2 ^ q) :
    2 * |modSwitchTorusRound word q M m v| ≤ 2 ^ (q - m) := by
  subst hM
  obtain ⟨e, he, hc⟩ := modSwitchTorus_round hq hw h hv
  exact two_abs_valMinAbs_le (Nat.sub_le _ _) he (by
    have := hc.sub_right (v : ℤ)
    simpa using this)

/-- `mod_switch<DstTorus>` of `v`, weighted `2^(srcQ - dstQ)`, is
`v + modSwitchTorusTorusRound v` modulo `2^srcQ`. -/
theorem modSwitchTorusTorusRound_spec (dstWord dstQ srcQ v : ℕ) :
    (modSwitchTorusTorus dstWord dstQ srcQ v : ℤ) * 2 ^ (srcQ - dstQ) ≡
      v + modSwitchTorusTorusRound dstWord dstQ srcQ v [ZMOD 2 ^ srcQ] := by
  have := (modEq_valMinAbs (q := srcQ)
    ((modSwitchTorusTorus dstWord dstQ srcQ v : ℤ) * 2 ^ (srcQ - dstQ) - v)).add_left (v : ℤ)
  rw [modSwitchTorusTorusRound]
  simpa using this

/-- Narrowing, `2 * |modSwitchTorusTorusRound v| ≤ 2^(srcQ - dstQ)`. -/
theorem modSwitchTorusTorusRound_abs {dstWord dstQ srcQ v : ℕ} (hd : dstQ ≤ dstWord)
    (hs : srcQ ≤ 64) (h : dstQ < srcQ) :
    2 * |modSwitchTorusTorusRound dstWord dstQ srcQ v| ≤ 2 ^ (srcQ - dstQ) := by
  obtain ⟨e, he, hc⟩ := modSwitchTorusTorus_round (v := v) hd hs h
  exact two_abs_valMinAbs_le (Nat.sub_le _ _) he (by
    have := hc.sub_right (v : ℤ)
    simpa using this)

end Torqus

end
