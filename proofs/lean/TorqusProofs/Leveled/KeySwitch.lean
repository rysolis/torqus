/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Leveled.Gadget
public import TorqusProofs.Leveled.ModSwitch
public import TorqusProofs.Leveled.Trgsw

/-!
# KeySwitch and its key

`tlwe::encrypt`, `key_switch_key::generate` and `leveled::KeySwitch`. Entry
`[i][j]` of the key is a TLWE of `z i / K^(j + 1)`, `z` the source secret.
`KeySwitch` takes a TLWE under `z` to one under the key's secret `s` whose
phase is the source phase, switched to the destination Torus, plus an error
from the key's noise and the digits' rounding.
-/

@[expose] public section

namespace Torqus

variable {R : Type*} [CommRing R] {n : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare each definition with `include/torqus/cryptor/detail/tlwe_cryptor.hpp`,
`include/torqus/structure/ciphertext/tlwe.hpp`,
`include/torqus/structure/key/key_switch_key.hpp` and
`include/torqus/operation/leveled/key_switch.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `tlwe::encrypt<Params>(secret, eng, message)`: `s i` is `secret[i]`, `a`
is `ct.a()` as `randomize` filled it, and `e` the `gaussian_noise` added last.

```cpp
TLWE<Torus, Params::n> ct;
randomize(ct.a(), eng.get());
for (uint32_t i = 0; i < ct.dimension(); ++i) {
  ct.b() += uint_for_t<Torus>(secret[i]) * static_cast<Torus>(ct.a()[i]);
}
ct.b() += message;
ct.b() += gaussian_noise<Torus>(eng.get(), alpha_of<Params>::value);
``` -/
def tlweEncrypt (s a : Fin n → R) (e m : R) : Tlwe R n :=
  ⟨a, (List.finRange n).foldl (fun b i => b + s i * a i) 0 + m + e⟩

/-- `lhs * rhs` for a `uint_for_t<Torus>` `lhs` and a `TLWE<Torus, n>`: each
coefficient times `lhs`.

```cpp
TLWE<Torus, n> res;
res.b() = lhs * Torus(rhs.b());
for (size_t i = 0; i < rhs.dimension(); ++i) {
  res.a()[i] = lhs * Torus(rhs.a()[i]);
}
``` -/
def tlweScale (d : R) (c : Tlwe R n) : Tlwe R n :=
  ⟨fun k => d * c.a k, d * c.b⟩

/-- `key_switch_key::generate<SrcLwe, DstLwe, Kst>(cryptor, secret)` for a
destination `ModTorus<q, Word>`: `cryptor.encrypt` is `tlwe::encrypt` under
the destination secret `s`, entry `[i][j]` gets `a i j` from `randomize` and
`e i j` as its noise, and `z i` is `secret[i]`. `gadget::entry` shifts in
`wide`, `std::common_type_t<Word, unsigned int>`, and `Kbit` is
`bit_width(K - 1)`, the model's `(K - 1).size`.

```cpp
for (uint32_t i = 0; i < SrcLwe::n; ++i) {
  for (size_t j = 0; j < t; ++j) {
    ksk[i][j] = cryptor.encrypt(uint_for_t<Torus>(secret[i]) *
                                gadget::entry<Torus, K>(j));
  }
}
``` -/
def keySwitchKeyGenerate {m : ℕ} (word wide q K t : ℕ) (s : Fin n → ZMod (2 ^ q))
    (a : Fin m → Fin t → Fin n → ZMod (2 ^ q)) (e : Fin m → Fin t → ZMod (2 ^ q))
    (z : Fin m → ℕ) : Fin m → Fin t → Tlwe (ZMod (2 ^ q)) n :=
  fun i j => tlweEncrypt s (a i j) (e i j)
    ((z i : ZMod (2 ^ q)) * (gadgetEntry word wide q (K - 1).size j : ZMod (2 ^ q)))

/-- `KeySwitch<SrcLwe, DstLwe, Kst>::exec_impl(src, ksk)` from a
`ModTorus<srcQ>` to a `ModTorus<dstQ, dstWord>`: `mod_switch<DstTorus>` is
`modSwitchTorusTorus`, `balanced::gadget_digit<Kst>` is `keySwitchDigit`, and
the digit, a `uint_for_t<DstTorus>`, multiplies as `ZMod (2^dstQ)`. `dst`
starts with `a()` all `0`.

```cpp
TLWE<DstTorus, n> dst;
dst.b() = mod_switch<DstTorus>(src.b());
for (size_t i = 0; i < SrcLwe::n; ++i) {
  DstTorus ai = mod_switch<DstTorus>(src.a()[i]);
  for (size_t j = 0; j < t; ++j) {
    dst -=
        key_switch_detail::balanced::gadget_digit<Kst>(ai, j) * ksk[i][j];
  }
}
return dst;
``` -/
def keySwitch {m : ℕ} (dstWord dstQ srcQ K t : ℕ) (src : Tlwe (ZMod (2 ^ srcQ)) m)
    (ksk : Fin m → Fin t → Tlwe (ZMod (2 ^ dstQ)) n) : Tlwe (ZMod (2 ^ dstQ)) n :=
  (List.finRange m).foldl
    (fun dst i =>
      let ai := modSwitchTorusTorus dstWord dstQ srcQ (src.a i).val
      (List.finRange t).foldl
        (fun dst (j : Fin t) =>
          tlweSub dst (tlweScale (keySwitchDigit dstWord dstQ K t ai j : ZMod (2 ^ dstQ))
            (ksk i j)))
        dst)
    ⟨0, (modSwitchTorusTorus dstWord dstQ srcQ src.b.val : ZMod (2 ^ dstQ))⟩

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: the error, written out

Not C++ code: the parts of `keySwitch`'s error, for the variance analysis.
`a' i` is `mod_switch<DstTorus>` of the source's `a()[i]`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- The key's noise `E` weighted by the digits: `-∑ i j, d_ij * E i j`, `d_ij`
digit `j` of `a' i`. -/
def keySwitchNoise {m : ℕ} (dstWord dstQ srcQ K t : ℕ) (src : Tlwe (ZMod (2 ^ srcQ)) m)
    (E : Fin m → Fin t → ℤ) : ℤ :=
  -∑ i, ∑ j : Fin t,
    keySwitchDigit dstWord dstQ K t (modSwitchTorusTorus dstWord dstQ srcQ (src.a i).val) j *
      E i j

/-- The digits' rounding error under the LWE secret `z`:
`-∑ i, z i * keySwitchDigitRound (a' i)`. -/
def keySwitchRound {m : ℕ} (dstWord dstQ srcQ K b t : ℕ) (src : Tlwe (ZMod (2 ^ srcQ)) m)
    (z : Fin m → ℕ) : ℤ :=
  -∑ i, (z i : ℤ) *
    keySwitchDigitRound dstWord dstQ K b t (modSwitchTorusTorus dstWord dstQ srcQ (src.a i).val)

/-- `mod_switch<DstTorus>`'s rounding of the source's phase under `z`, when it
narrows: the rounding error of `b()` minus `z i` times that of `a()[i]`. -/
def keySwitchModRound {m : ℕ} (dstWord dstQ srcQ : ℕ) (src : Tlwe (ZMod (2 ^ srcQ)) m)
    (z : Fin m → ℕ) : ℤ :=
  modSwitchTorusTorusRound dstWord dstQ srcQ src.b.val -
    ∑ i, (z i : ℤ) * modSwitchTorusTorusRound dstWord dstQ srcQ (src.a i).val

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

private theorem foldl_add (f : Fin n → R) (l : List (Fin n)) (x : R) :
    l.foldl (fun b i => b + f i) x = x + (l.map f).sum := by
  induction l generalizing x with
  | nil => simp
  | cons i l ih => rw [List.foldl_cons, ih, List.map_cons, List.sum_cons]; ring

private theorem tlwePhase_foldl {α : Type*} (s : Fin n → R) (h : Tlwe R n → α → Tlwe R n)
    (c : α → R) (hh : ∀ x i, tlwePhase s (h x i) = tlwePhase s x - c i) (l : List α)
    (x : Tlwe R n) : tlwePhase s (l.foldl h x) = tlwePhase s x - (l.map c).sum := by
  induction l generalizing x with
  | nil => simp
  | cons i l ih => rw [List.foldl_cons, ih, hh, List.map_cons, List.sum_cons]; ring

private theorem tlwePhase_tlweScale (s : Fin n → R) (d : R) (c : Tlwe R n) :
    tlwePhase s (tlweScale d c) = d * tlwePhase s c := by
  simp only [tlwePhase, tlweScale, mul_sub, Finset.mul_sum]
  congr 1
  exact Finset.sum_congr rfl fun _ _ => by ring

private theorem abs_le_half {x : ℤ} {c : ℕ} (h : 2 * |x| ≤ c) : |x| ≤ ((c / 2 : ℕ) : ℤ) := by
  rw [Int.natCast_div]
  generalize |x| = y at *
  push_cast
  omega

theorem keySwitchDigit_abs_le {word q K b t : ℕ} (hG : GadgetParams word q K b t) (v i : ℕ) :
    |keySwitchDigit word q K t v i| ≤ ((K / 2 : ℕ) : ℤ) := by
  obtain ⟨hK, hb, ht, hq⟩ := hG
  have h := keySwitchDigit_mem ⟨hK, hb, ht, hq⟩ v i
  have h2 : ((K / 2 : ℕ) : ℤ) * 2 = K := by
    have : K / 2 * 2 = K := Nat.div_mul_cancel (hK ▸ dvd_pow_self 2 (by omega))
    exact_mod_cast this
  rw [abs_le]
  constructor <;> omega

/-- The phase of `keySwitch`: the switched `b` minus each key entry's phase
weighted by its digit. -/
private theorem tlwePhase_keySwitch_eq {m dstWord dstQ srcQ K t : ℕ} (s : Fin n → ZMod (2 ^ dstQ))
    (src : Tlwe (ZMod (2 ^ srcQ)) m) (ksk : Fin m → Fin t → Tlwe (ZMod (2 ^ dstQ)) n) :
    tlwePhase s (keySwitch dstWord dstQ srcQ K t src ksk) =
      (modSwitchTorusTorus dstWord dstQ srcQ src.b.val : ZMod (2 ^ dstQ)) -
        ∑ i, ∑ j : Fin t,
          (keySwitchDigit dstWord dstQ K t (modSwitchTorusTorus dstWord dstQ srcQ (src.a i).val) j :
            ZMod (2 ^ dstQ)) * tlwePhase s (ksk i j) := by
  rw [keySwitch, tlwePhase_foldl s _ (fun i => ∑ j : Fin t,
      (keySwitchDigit dstWord dstQ K t (modSwitchTorusTorus dstWord dstQ srcQ (src.a i).val) j :
        ZMod (2 ^ dstQ)) * tlwePhase s (ksk i j)), ← Fin.sum_univ_def]
  · simp [tlwePhase]
  · intro x i
    rw [tlwePhase_foldl s _ (fun (j : Fin t) => (keySwitchDigit dstWord dstQ K t
        (modSwitchTorusTorus dstWord dstQ srcQ (src.a i).val) j : ZMod (2 ^ dstQ)) *
          tlwePhase s (ksk i j)), ← Fin.sum_univ_def]
    intro x j
    rw [tlwePhase_sub, tlwePhase_tlweScale]

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `tlwe::encrypt` of `m` with noise `e` has phase `m + e`. -/
theorem tlwePhase_tlweEncrypt (s a : Fin n → R) (e m : R) :
    tlwePhase s (tlweEncrypt s a e m) = m + e := by
  rw [tlwePhase, tlweEncrypt, foldl_add, ← Fin.sum_univ_def]
  ring

/-- Entry `[i][j]` of the key, `K = 2^b`, has phase
`z i * 2^(q - b * (j + 1)) + e i j` under the destination secret `s`:
`z i / K^(j + 1)` on the torus, plus its noise. -/
theorem tlwePhase_keySwitchKeyGenerate {m word wide q K b t : ℕ} (hK : K = 2 ^ b)
    (hb : 1 ≤ b) (hq : q ≤ word) (hw : word ≤ wide) (s : Fin n → ZMod (2 ^ q))
    (a : Fin m → Fin t → Fin n → ZMod (2 ^ q)) (e : Fin m → Fin t → ZMod (2 ^ q))
    (z : Fin m → ℕ) (i : Fin m) (j : Fin t) :
    tlwePhase s (keySwitchKeyGenerate word wide q K t s a e z i j) =
      ((z i * 2 ^ (q - b * (j + 1)) : ℕ) : ZMod (2 ^ q)) + e i j := by
  rw [keySwitchKeyGenerate, tlwePhase_tlweEncrypt, gadgetEntry_eq hq hw, hK,
    size_two_pow_sub_one hb, ZMod.natCast_mod]
  push_cast
  ring

/-- With key entries of phase `z i * 2^(dstQ - b * (j + 1)) + E i j`, as
`tlwePhase_keySwitchKeyGenerate` gives, `KeySwitch`'s output has phase
`b' - ∑ i, z i * a' i` under the key's secret `s`, plus `keySwitchNoise` and
`keySwitchRound`. Here `a' i` and `b'` are `mod_switch<DstTorus>` of the
source's `a()[i]` and `b()`. -/
theorem tlwePhase_keySwitch_err {m dstWord dstQ srcQ K b t : ℕ} (s : Fin n → ZMod (2 ^ dstQ))
    (src : Tlwe (ZMod (2 ^ srcQ)) m) (ksk : Fin m → Fin t → Tlwe (ZMod (2 ^ dstQ)) n)
    (z : Fin m → ℕ) (E : Fin m → Fin t → ℤ)
    (hksk : ∀ i j, tlwePhase s (ksk i j) =
      ((z i * 2 ^ (dstQ - b * (j + 1)) : ℕ) : ZMod (2 ^ dstQ)) + (E i j : ZMod (2 ^ dstQ))) :
    tlwePhase s (keySwitch dstWord dstQ srcQ K t src ksk) =
      (modSwitchTorusTorus dstWord dstQ srcQ src.b.val : ZMod (2 ^ dstQ)) -
        ∑ i, (z i : ZMod (2 ^ dstQ)) *
          (modSwitchTorusTorus dstWord dstQ srcQ (src.a i).val : ZMod (2 ^ dstQ)) +
        ((keySwitchNoise dstWord dstQ srcQ K t src E +
          keySwitchRound dstWord dstQ srcQ K b t src z : ℤ) : ZMod (2 ^ dstQ)) := by
  set ρ : Fin m → ℕ := fun i => modSwitchTorusTorus dstWord dstQ srcQ (src.a i).val with hρ
  set d : Fin m → ℕ → ℤ := fun i j => keySwitchDigit dstWord dstQ K t (ρ i) j with hd
  set ε : Fin m → ℤ := fun i => keySwitchDigitRound dstWord dstQ K b t (ρ i) with hεd
  have hcast : ∀ i, ∑ j : Fin t, (d i j : ZMod (2 ^ dstQ)) * (2 : ZMod (2 ^ dstQ)) ^
      (dstQ - b * (j + 1)) = (ρ i : ZMod (2 ^ dstQ)) + (ε i : ZMod (2 ^ dstQ)) := by
    intro i
    have hc := keySwitchDigitRound_spec dstWord dstQ K b t (ρ i)
    rw [← Fin.sum_univ_eq_sum_range (fun j => d i j * 2 ^ (dstQ - b * (j + 1)))] at hc
    have := (ZMod.intCast_eq_intCast_iff' _ _ (2 ^ dstQ)).mpr (by exact_mod_cast hc)
    push_cast at this
    exact this
  have hi : ∀ i, ∑ j : Fin t, (d i j : ZMod (2 ^ dstQ)) * tlwePhase s (ksk i j) =
      (z i : ZMod (2 ^ dstQ)) * ((ρ i : ZMod (2 ^ dstQ)) + (ε i : ZMod (2 ^ dstQ))) +
        ∑ j : Fin t, (d i j : ZMod (2 ^ dstQ)) * (E i j : ZMod (2 ^ dstQ)) := by
    intro i
    rw [← hcast i, Finset.mul_sum, ← Finset.sum_add_distrib]
    refine Finset.sum_congr rfl fun j _ => ?_
    rw [hksk]
    push_cast
    ring
  rw [tlwePhase_keySwitch_eq]
  simp only [hd, hρ, hεd] at hi ⊢
  simp only [hi, mul_add, Finset.sum_add_distrib, keySwitchNoise, keySwitchRound]
  push_cast
  ring

/-- With the key's noise at most `β`, `|keySwitchNoise| ≤ m * t * (K / 2) * β`. -/
theorem abs_keySwitchNoise_le {m dstWord dstQ srcQ K b t β : ℕ} (hK : K = 2 ^ b) (hb : 1 ≤ b)
    (ht : b * t ≤ dstQ) (hq : dstQ ≤ dstWord) (src : Tlwe (ZMod (2 ^ srcQ)) m)
    (E : Fin m → Fin t → ℤ) (hE : ∀ i j, |E i j| ≤ β) :
    |keySwitchNoise dstWord dstQ srcQ K t src E| ≤ m * t * ((K / 2 : ℕ) : ℤ) * β := by
  rw [keySwitchNoise, abs_neg]
  calc _ ≤ ∑ i, ∑ j : Fin t, |keySwitchDigit dstWord dstQ K t
          (modSwitchTorusTorus dstWord dstQ srcQ (src.a i).val) j * E i j| :=
        (Finset.abs_sum_le_sum_abs _ _).trans
          (Finset.sum_le_sum fun i _ => Finset.abs_sum_le_sum_abs _ _)
    _ ≤ ∑ _i : Fin m, ∑ _j : Fin t, ((K / 2 : ℕ) : ℤ) * β := by
      gcongr with i _ j _
      rw [abs_mul]
      exact mul_le_mul (keySwitchDigit_abs_le ⟨hK, hb, ht, hq⟩ _ _) (hE i j) (abs_nonneg _)
        (by positivity)
    _ = _ := by simp only [Finset.sum_const, Finset.card_univ, Fintype.card_fin,
      nsmul_eq_mul]; ring

/-- `|keySwitchRound| ≤ (∑ i, z i) * ε`, `ε = 2^(dstQ - b * t) / 2`. -/
theorem abs_keySwitchRound_le {m dstWord dstQ srcQ K b t : ℕ} (hK : K = 2 ^ b) (hb : 1 ≤ b)
    (ht : b * t ≤ dstQ) (hq : dstQ ≤ dstWord) (src : Tlwe (ZMod (2 ^ srcQ)) m)
    (z : Fin m → ℕ) :
    |keySwitchRound dstWord dstQ srcQ K b t src z| ≤
      ((∑ i, z i : ℕ) : ℤ) * ((2 ^ (dstQ - b * t) / 2 : ℕ) : ℤ) := by
  rw [keySwitchRound, abs_neg]
  calc _ ≤ ∑ i, |(z i : ℤ) * keySwitchDigitRound dstWord dstQ K b t
          (modSwitchTorusTorus dstWord dstQ srcQ (src.a i).val)| := Finset.abs_sum_le_sum_abs _ _
    _ ≤ ∑ i, (z i : ℤ) * ((2 ^ (dstQ - b * t) / 2 : ℕ) : ℤ) := by
      gcongr with i _
      rw [abs_mul, Nat.abs_cast]
      have h := keySwitchDigitRound_abs ⟨hK, hb, ht, hq⟩
        (modSwitchTorusTorus dstWord dstQ srcQ (src.a i).val)
      exact mul_le_mul_of_nonneg_left (abs_le_half (by exact_mod_cast h)) (by positivity)
    _ = _ := by push_cast; rw [Finset.sum_mul]

/-- When `mod_switch` narrows, `dstQ < srcQ`, `b' - ∑ i, z i * a' i`, weighted
`2^(srcQ - dstQ)`, is the source's phase under `z` plus `keySwitchModRound`. -/
theorem keySwitch_modRound {m dstWord dstQ srcQ : ℕ} (hs : dstQ ≤ srcQ)
    (src : Tlwe (ZMod (2 ^ srcQ)) m) (z : Fin m → ℕ) :
    ((((modSwitchTorusTorus dstWord dstQ srcQ src.b.val : ZMod (2 ^ dstQ)) -
        ∑ i, (z i : ZMod (2 ^ dstQ)) *
          (modSwitchTorusTorus dstWord dstQ srcQ (src.a i).val : ZMod (2 ^ dstQ))).val *
          2 ^ (srcQ - dstQ) : ℕ) : ZMod (2 ^ srcQ)) =
      tlwePhase (fun i => (z i : ZMod (2 ^ srcQ))) src +
        (keySwitchModRound dstWord dstQ srcQ src z : ZMod (2 ^ srcQ)) := by
  set ρ : ℕ → ℕ := fun v => modSwitchTorusTorus dstWord dstQ srcQ v with hρ
  have heRc : ∀ v, ((ρ v : ZMod (2 ^ srcQ))) * 2 ^ (srcQ - dstQ) =
      (v : ZMod (2 ^ srcQ)) + (modSwitchTorusTorusRound dstWord dstQ srcQ v : ZMod (2 ^ srcQ)) := by
    intro v
    have := (ZMod.intCast_eq_intCast_iff' _ _ (2 ^ srcQ)).mpr
      (by exact_mod_cast modSwitchTorusTorusRound_spec dstWord dstQ srcQ v)
    push_cast at this
    exact this
  set x := (ρ src.b.val : ZMod (2 ^ dstQ)) - ∑ i, (z i : ZMod (2 ^ dstQ)) * (ρ (src.a i).val)
    with hx
  have hv : ((x.val : ℤ)) ≡ (ρ src.b.val : ℤ) - ∑ i, (z i : ℤ) * (ρ (src.a i).val)
      [ZMOD 2 ^ dstQ] := by
    have := (ZMod.intCast_eq_intCast_iff' (x.val : ℤ)
      ((ρ src.b.val : ℤ) - ∑ i, (z i : ℤ) * (ρ (src.a i).val)) (2 ^ dstQ)).mp
      (by push_cast; simp [hx])
    exact_mod_cast this
  have hv' := hv.mul_right' (c := 2 ^ (srcQ - dstQ))
  rw [← pow_add, Nat.add_sub_cancel' hs] at hv'
  have := (ZMod.intCast_eq_intCast_iff' _ _ (2 ^ srcQ)).mpr (by exact_mod_cast hv')
  push_cast at this ⊢
  rw [this, sub_mul, Finset.sum_mul, heRc]
  simp only [mul_assoc, heRc]
  simp only [tlwePhase, keySwitchModRound, ZMod.natCast_val, ZMod.cast_id', id, mul_add,
    Finset.sum_add_distrib]
  push_cast
  ring

/-- Narrowing, `2 * |keySwitchModRound| ≤ (1 + ∑ i, z i) * 2^(srcQ - dstQ)`. -/
theorem abs_keySwitchModRound_le {m dstWord dstQ srcQ : ℕ} (hq : dstQ ≤ dstWord)
    (h64 : srcQ ≤ 64) (hs : dstQ < srcQ) (src : Tlwe (ZMod (2 ^ srcQ)) m) (z : Fin m → ℕ) :
    2 * |keySwitchModRound dstWord dstQ srcQ src z| ≤
      ((1 + ∑ i, z i : ℕ) : ℤ) * 2 ^ (srcQ - dstQ) := by
  set eR : ℕ → ℤ := fun v => modSwitchTorusTorusRound dstWord dstQ srcQ v
  have heR : ∀ v, 2 * |eR v| ≤ 2 ^ (srcQ - dstQ) :=
    fun v => modSwitchTorusTorusRound_abs hq h64 hs
  change 2 * |eR src.b.val - ∑ i, (z i : ℤ) * eR (src.a i).val| ≤ _
  calc 2 * |eR src.b.val - ∑ i, (z i : ℤ) * eR (src.a i).val|
      ≤ 2 * |eR src.b.val| + ∑ i, (z i : ℤ) * (2 * |eR (src.a i).val|) := by
        have h1 := abs_sub (eR src.b.val) (∑ i, (z i : ℤ) * eR (src.a i).val)
        have h2 : |∑ i, (z i : ℤ) * eR (src.a i).val| ≤ ∑ i, (z i : ℤ) * |eR (src.a i).val| :=
          (Finset.abs_sum_le_sum_abs _ _).trans (le_of_eq (Finset.sum_congr rfl fun i _ => by
            rw [abs_mul, Nat.abs_cast]))
        have h3 : ∑ i, (z i : ℤ) * (2 * |eR (src.a i).val|) =
            2 * ∑ i, (z i : ℤ) * |eR (src.a i).val| := by
          rw [Finset.mul_sum]; exact Finset.sum_congr rfl fun _ _ => by ring
        linarith
    _ ≤ 2 ^ (srcQ - dstQ) + ∑ i, (z i : ℤ) * 2 ^ (srcQ - dstQ) := by
        gcongr with i _
        · exact heR _
        · exact heR _
    _ = _ := by push_cast; rw [← Finset.sum_mul]; ring

/-- With key entries of phase `z i * 2^(dstQ - b * (j + 1)) + E i j`, as
`tlwePhase_keySwitchKeyGenerate` gives, and `|E i j| ≤ β`, `KeySwitch`'s
output has phase `b' - ∑ i, z i * a' i` under the key's secret `s`, plus an
error of at most `m * t * (K / 2) * β + (∑ i, z i) * ε`,
`ε = 2^(dstQ - b * t) / 2`. Here `a' i` and `b'` are `mod_switch<DstTorus>`
of the source's `a()[i]` and `b()`. -/
theorem tlwePhase_keySwitch {m dstWord dstQ srcQ K b t β : ℕ} (hK : K = 2 ^ b) (hb : 1 ≤ b)
    (ht : b * t ≤ dstQ) (hq : dstQ ≤ dstWord) (s : Fin n → ZMod (2 ^ dstQ))
    (src : Tlwe (ZMod (2 ^ srcQ)) m) (ksk : Fin m → Fin t → Tlwe (ZMod (2 ^ dstQ)) n)
    (z : Fin m → ℕ) (E : Fin m → Fin t → ℤ) (hE : ∀ i j, |E i j| ≤ β)
    (hksk : ∀ i j, tlwePhase s (ksk i j) =
      ((z i * 2 ^ (dstQ - b * (j + 1)) : ℕ) : ZMod (2 ^ dstQ)) + (E i j : ZMod (2 ^ dstQ))) :
    ∃ err : ℤ,
      |err| ≤ m * t * ((K / 2 : ℕ) : ℤ) * β +
        ((∑ i, z i : ℕ) : ℤ) * ((2 ^ (dstQ - b * t) / 2 : ℕ) : ℤ) ∧
      tlwePhase s (keySwitch dstWord dstQ srcQ K t src ksk) =
        (modSwitchTorusTorus dstWord dstQ srcQ src.b.val : ZMod (2 ^ dstQ)) -
          ∑ i, (z i : ZMod (2 ^ dstQ)) *
            (modSwitchTorusTorus dstWord dstQ srcQ (src.a i).val : ZMod (2 ^ dstQ)) +
          (err : ZMod (2 ^ dstQ)) := by
  refine ⟨keySwitchNoise dstWord dstQ srcQ K t src E +
      keySwitchRound dstWord dstQ srcQ K b t src z,
    ?_, tlwePhase_keySwitch_err s src ksk z E hksk⟩
  have h1 := abs_keySwitchNoise_le hK hb ht hq src E hE
  have h2 := abs_keySwitchRound_le hK hb ht hq src z
  calc _ ≤ |keySwitchNoise dstWord dstQ srcQ K t src E| +
        |keySwitchRound dstWord dstQ srcQ K b t src z| := abs_add_le _ _
    _ ≤ _ := by linarith

/-- `tlwePhase_keySwitch_err` when `mod_switch` widens, `srcQ ≤ dstQ`: the
output's phase is the source's phase under `z` times `2^(dstQ - srcQ)`, the
same point of the torus, plus `keySwitchNoise` and `keySwitchRound`. -/
theorem tlwePhase_keySwitch_widen_err {m dstWord dstQ srcQ K b t : ℕ}
    (hq : dstQ ≤ dstWord) (h64 : dstQ ≤ 64)
    (hs : srcQ ≤ dstQ) (s : Fin n → ZMod (2 ^ dstQ)) (src : Tlwe (ZMod (2 ^ srcQ)) m)
    (ksk : Fin m → Fin t → Tlwe (ZMod (2 ^ dstQ)) n) (z : Fin m → ℕ)
    (E : Fin m → Fin t → ℤ)
    (hksk : ∀ i j, tlwePhase s (ksk i j) =
      ((z i * 2 ^ (dstQ - b * (j + 1)) : ℕ) : ZMod (2 ^ dstQ)) + (E i j : ZMod (2 ^ dstQ))) :
    tlwePhase s (keySwitch dstWord dstQ srcQ K t src ksk) =
      (((tlwePhase (fun i => (z i : ZMod (2 ^ srcQ))) src).val * 2 ^ (dstQ - srcQ) : ℕ) :
        ZMod (2 ^ dstQ)) +
        ((keySwitchNoise dstWord dstQ srcQ K t src E +
          keySwitchRound dstWord dstQ srcQ K b t src z : ℤ) : ZMod (2 ^ dstQ)) := by
  rw [tlwePhase_keySwitch_err (b := b) s src ksk z E hksk,
    modSwitchTorusTorus_widen hq h64 hs (ZMod.val_lt _)]
  simp only [modSwitchTorusTorus_widen hq h64 hs (ZMod.val_lt _)]
  congr 1
  set φ := tlwePhase (fun i => (z i : ZMod (2 ^ srcQ))) src with hφ
  have hv : ((φ.val : ℤ)) ≡ (src.b.val : ℤ) - ∑ i, (z i : ℤ) * (src.a i).val
      [ZMOD 2 ^ srcQ] := by
    have := (ZMod.intCast_eq_intCast_iff' (φ.val : ℤ)
      ((src.b.val : ℤ) - ∑ i, (z i : ℤ) * (src.a i).val) (2 ^ srcQ)).mp
      (by push_cast; simp [hφ, tlwePhase])
    exact_mod_cast this
  have hv' := hv.mul_right' (c := 2 ^ (dstQ - srcQ))
  rw [← pow_add, Nat.add_sub_cancel' hs] at hv'
  have := (ZMod.intCast_eq_intCast_iff' _ _ (2 ^ dstQ)).mpr (by exact_mod_cast hv')
  push_cast at this ⊢
  rw [this, sub_mul, Finset.sum_mul]
  congr 1
  exact Finset.sum_congr rfl fun _ _ => by ring

/-- `tlwePhase_keySwitch` when `mod_switch` widens, `srcQ ≤ dstQ`: the output's
phase is the source's phase under `z` times `2^(dstQ - srcQ)`, the same point
of the torus, plus the error. With `srcQ = dstQ` it is the source's phase. -/
theorem tlwePhase_keySwitch_widen {m dstWord dstQ srcQ K b t β : ℕ} (hK : K = 2 ^ b)
    (hb : 1 ≤ b) (ht : b * t ≤ dstQ) (hq : dstQ ≤ dstWord) (h64 : dstQ ≤ 64)
    (hs : srcQ ≤ dstQ) (s : Fin n → ZMod (2 ^ dstQ)) (src : Tlwe (ZMod (2 ^ srcQ)) m)
    (ksk : Fin m → Fin t → Tlwe (ZMod (2 ^ dstQ)) n) (z : Fin m → ℕ)
    (E : Fin m → Fin t → ℤ) (hE : ∀ i j, |E i j| ≤ β)
    (hksk : ∀ i j, tlwePhase s (ksk i j) =
      ((z i * 2 ^ (dstQ - b * (j + 1)) : ℕ) : ZMod (2 ^ dstQ)) + (E i j : ZMod (2 ^ dstQ))) :
    ∃ err : ℤ,
      |err| ≤ m * t * ((K / 2 : ℕ) : ℤ) * β +
        ((∑ i, z i : ℕ) : ℤ) * ((2 ^ (dstQ - b * t) / 2 : ℕ) : ℤ) ∧
      tlwePhase s (keySwitch dstWord dstQ srcQ K t src ksk) =
        (((tlwePhase (fun i => (z i : ZMod (2 ^ srcQ))) src).val * 2 ^ (dstQ - srcQ) : ℕ) :
          ZMod (2 ^ dstQ)) + (err : ZMod (2 ^ dstQ)) := by
  refine ⟨keySwitchNoise dstWord dstQ srcQ K t src E +
      keySwitchRound dstWord dstQ srcQ K b t src z,
    ?_, tlwePhase_keySwitch_widen_err hq h64 hs s src ksk z E hksk⟩
  have h1 := abs_keySwitchNoise_le hK hb ht hq src E hE
  have h2 := abs_keySwitchRound_le hK hb ht hq src z
  calc _ ≤ |keySwitchNoise dstWord dstQ srcQ K t src E| +
        |keySwitchRound dstWord dstQ srcQ K b t src z| := abs_add_le _ _
    _ ≤ _ := by linarith

/-- `tlwePhase_keySwitch` when `mod_switch` narrows, `dstQ < srcQ`: there is
an `x`, the output's phase up to the error, that is the source's phase under
`z` rounded to a multiple of `2^-dstQ`: `x * 2^(srcQ - dstQ)` is the phase
plus an `e` with `2 * |e| ≤ (1 + ∑ i, z i) * 2^(srcQ - dstQ)`. -/
theorem tlwePhase_keySwitch_round {m dstWord dstQ srcQ K b t β : ℕ} (hK : K = 2 ^ b)
    (hb : 1 ≤ b) (ht : b * t ≤ dstQ) (hq : dstQ ≤ dstWord) (h64 : srcQ ≤ 64)
    (hs : dstQ < srcQ) (s : Fin n → ZMod (2 ^ dstQ)) (src : Tlwe (ZMod (2 ^ srcQ)) m)
    (ksk : Fin m → Fin t → Tlwe (ZMod (2 ^ dstQ)) n) (z : Fin m → ℕ)
    (E : Fin m → Fin t → ℤ) (hE : ∀ i j, |E i j| ≤ β)
    (hksk : ∀ i j, tlwePhase s (ksk i j) =
      ((z i * 2 ^ (dstQ - b * (j + 1)) : ℕ) : ZMod (2 ^ dstQ)) + (E i j : ZMod (2 ^ dstQ))) :
    ∃ x : ZMod (2 ^ dstQ),
      (∃ e : ℤ, 2 * |e| ≤ ((1 + ∑ i, z i : ℕ) : ℤ) * 2 ^ (srcQ - dstQ) ∧
        ((x.val * 2 ^ (srcQ - dstQ) : ℕ) : ZMod (2 ^ srcQ)) =
          tlwePhase (fun i => (z i : ZMod (2 ^ srcQ))) src + (e : ZMod (2 ^ srcQ))) ∧
      ∃ err : ℤ,
        |err| ≤ m * t * ((K / 2 : ℕ) : ℤ) * β +
          ((∑ i, z i : ℕ) : ℤ) * ((2 ^ (dstQ - b * t) / 2 : ℕ) : ℤ) ∧
        tlwePhase s (keySwitch dstWord dstQ srcQ K t src ksk) = x + (err : ZMod (2 ^ dstQ)) := by
  obtain ⟨err, herr, heq⟩ := tlwePhase_keySwitch hK hb ht hq s src ksk z E hE hksk
  exact ⟨_, ⟨keySwitchModRound dstWord dstQ srcQ src z, abs_keySwitchModRound_le hq h64 hs src z,
    keySwitch_modRound hs.le src z⟩, err, herr, heq⟩

end Torqus

end
