/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Leveled.Phase

/-!
# TRGSW encryption

`trgsw::encrypt` and `trgsw::public_encrypt`: a TRGSW of `μ` is TRLWEs of `0`
to which `ct += mu * gadget::matrix<B>` adds `μ / B^(j + 1)` on the torus, in the
constant coefficient of `a()` of row `j` and of `b()` of row `l + j`, so the
phase of row `j` is its noise minus `μ / B^(j + 1)` times the secret, and that
of row `l + j` is its noise plus `μ / B^(j + 1)`.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {R : Type*} [CommRing R] {N l : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare each definition with `include/torqus/cryptor/detail/trgsw_cryptor.hpp`,
`include/torqus/cryptor/detail/trlwe_cryptor.hpp`,
`include/torqus/structure/ciphertext/trgsw.hpp`,
`include/torqus/structure/gadget/gadget_matrix.hpp`,
`include/torqus/primitive/torus.hpp` and `include/torqus/primitive/uint.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- A `TRGSW<Torus, N, l>`: row `r` is `ct[r]`. -/
abbrev Trgsw (R : Type*) (N l : ℕ) := Fin (2 * l) → Trlwe R N

/-- Row `ct[j]`, whose `a()` gets the message. -/
def Trgsw.rowA (j : Fin l) : Fin (2 * l) := ⟨j, by omega⟩

/-- Row `ct[l + j]`, whose `b()` gets the message. -/
def Trgsw.rowB (j : Fin l) : Fin (2 * l) := ⟨l + j, by omega⟩

/-- `gadget::entry<Torus, B>(j)`, `1 / B^(j + 1)` with `B = 2^b`, for a
`ModTorus<q, Word>`: `word` is the width of `Word` and `wide` that of `Wide`.
The shift wraps at `wide` bits, the cast to `Word` at `word` bits, and
`ModTorus`'s constructor masks the result to `q` bits.

```cpp
using Wide = std::common_type_t<typename Torus::raw_value_type, unsigned int>;
return Torus(Wide{1} << (Torus::qbit - Bbit * (j + 1)));

constexpr explicit ModTorus(Raw raw = 0) noexcept
    : value_(static_cast<raw_value_type>(raw) & mask()) {}

static constexpr raw_value_type mask() noexcept {
  return std::numeric_limits<raw_value_type>::max() >>
         (std::numeric_limits<raw_value_type>::digits - qbit);
}
``` -/
def gadgetEntry (word wide q b j : ℕ) : ℕ :=
  ((1 <<< (q - b * (j + 1))) % 2 ^ wide % 2 ^ word) &&& ((2 ^ word - 1) >>> (word - q))

/-- `p[0] = p[0] + m`. -/
def addAtZero [NeZero N] (p : Fin N → R) (m : R) : Fin N → R :=
  Function.update p 0 (p 0 + m)

/-- `ct += mu * gadget::matrix<B>`, `B = 2^b`, for a `ModTorus<q, Word>` and `mu`
already a `raw_value_type`: written row by row, row `r < l` is `ct[j]` with
`j = r`, and row `r ≥ l` is `ct[l + j]` with `j = r - l`. `uint_for_t<Torus>(mu)`
times a `ModTorus` is their product in `ZMod (2^q)`.

```cpp
for (size_t j = 0; j < l; ++j) {
  const Torus m = uint_for_t<Torus>(g.mu) * gadget::entry<Torus, B>(j);
  ct[j].a()[0] = static_cast<Torus>(ct[j].a()[0]) + m;
  ct[l + j].b()[0] = static_cast<Torus>(ct[l + j].b()[0]) + m;
}
``` -/
def addGadgetMultiple [NeZero N] (word wide q b : ℕ) (ct : Trgsw (ZMod (2 ^ q)) N l) (mu : ℕ) :
    Trgsw (ZMod (2 ^ q)) N l :=
  fun r =>
    if (r : ℕ) < l then
      ⟨addAtZero (ct r).a ((mu : ZMod (2 ^ q)) * gadgetEntry word wide q b r), (ct r).b⟩
    else ⟨(ct r).a, addAtZero (ct r).b ((mu : ZMod (2 ^ q)) * gadgetEntry word wide q b (r - l))⟩

/-- `trlwe::encrypt<Params>(secret, eng, pt)`: `a` is `ct.a()` as `randomize`
filled it, and `e i` the `gaussian_noise` added to `b()[i]`. `pt + expr` is
`operator+(Poly lhs, const Expr&)`, which adds `secret_poly * a` with `+=` to a
copy of `pt`: `schoolbookAddAssign s a pt`.

```cpp
TRLWE<Torus, N> ct;
randomize(ct.a(), eng.get());
Poly<uint_for_t<Torus>, N> secret_poly(secret.get(), secret.get() + N);
ct.b() = pt + SchoolbookPolyMul::multiply(secret_poly, ct.a());
for (uint32_t i = 0; i < N; ++i) {
  ct.b()[i] = static_cast<Torus>(ct.b()[i]) +
              gaussian_noise<Torus>(eng.get(), alpha_of<Params>::value);
}
``` -/
def trlweEncrypt (s a e pt : Fin N → R) : Trlwe R N :=
  ⟨a, fun i => schoolbookAddAssign s a pt i + e i⟩

/-- `trgsw::encrypt<Params>(secret, eng, pt)` for a `ModTorus<q, Word>` and a
base `B = 2^b`: `s i` is `secret[i]`, row `r`'s `a()` as `randomize` filled
it is `a r`, the noise added to its `b()[i]` is `e r i`, and `pt0` is
`static_cast<raw_value_type>(pt[0])`. Each row is `trlweEncrypt` of `0`; the
order the loop encrypts them in only decides which of `eng`'s draws each row
gets.

```cpp
TRGSW<Torus, N, l> ct;
for (size_t j = 0; j < l; ++j) {
  ct[j] = trlwe::encrypt<Params>(secret, eng, Poly<Torus, N>());
  ct[l + j] = trlwe::encrypt<Params>(secret, eng, Poly<Torus, N>());
}
ct += static_cast<typename Torus::raw_value_type>(pt[0]) *
      gadget::matrix<Params::B>;
``` -/
def trgswEncrypt [NeZero N] (word wide q b : ℕ) (s : Fin N → ZMod (2 ^ q))
    (a e : Fin (2 * l) → Fin N → ZMod (2 ^ q)) (pt0 : ℕ) : Trgsw (ZMod (2 ^ q)) N l :=
  addGadgetMultiple word wide q b (fun r => trlweEncrypt s (a r) (e r) 0) pt0

/-- `ct += pk[i]` on a `TRGSW`: `trlweAdd` on each row.

```cpp
TRGSW& operator+=(const TRGSW& other) {
  for (size_t i = 0; i < trlwe_rows_.size(); ++i) {
    trlwe_rows_[i] += other.trlwe_rows_[i];
  }
  return *this;
}
``` -/
def trgswAdd (lhs rhs : Trgsw R N l) : Trgsw R N l :=
  fun r => trlweAdd (lhs r) (rhs r)

/-- `trgsw::public_encrypt<Params, K>(pk, eng, pt)`: `pick i` is what
`dist(eng)` returned for sample `i`, and `pt0` is
`static_cast<raw_value_type>(pt[0])`. A default `TRGSW` has every coefficient 0.

```cpp
TRGSW<Torus, Params::N, l> ct;
for (uint32_t i = 0; i < PkSamples; ++i) {
  if (dist(eng)) {
    ct += pk[i];
  }
}
```
followed by `ct += pt0 * gadget::matrix<B>`, as in `trgswEncrypt`. -/
def trgswPublicEncrypt [NeZero N] {K : ℕ} (word wide q b : ℕ)
    (pk : Fin K → Trgsw (ZMod (2 ^ q)) N l) (pick : Fin K → Bool) (pt0 : ℕ) :
    Trgsw (ZMod (2 ^ q)) N l :=
  addGadgetMultiple word wide q b
    ((List.finRange K).foldl (fun ct i => if pick i then trgswAdd ct (pk i) else ct)
      (fun _ => ⟨0, 0⟩))
    pt0

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: specification

The objects the results are stated in. Check each against its docstring.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `bk` is a TRGSW of `μm` under the secret `s`, gadget bits `b`, its rows'
noise `E`: row `A i`'s phase is `E (A i) - μm * 2^(q - b * (i + 1)) * s` and
row `B i`'s `E (B i) + μm * 2^(q - b * (i + 1))`, as `trgsw::encrypt` makes
(`trlwePhase_trgswEncrypt_rowA`, `_rowB`). -/
def IsTrgsw {q N l : ℕ} (b : ℕ) (s : Fin N → ℤ) (μm : ℕ) (E : Fin (2 * l) → Fin N → ℤ)
    (bk : Trgsw (ZMod (2 ^ q)) N l) : Prop :=
  (∀ i : Fin l, trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk (Trgsw.rowA i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j => (E (Trgsw.rowA i) j : ZMod (2 ^ q))) -
          C ((μm * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)) *
            toPoly (fun j => (s j : ZMod (2 ^ q))))) ∧
  (∀ i : Fin l, trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk (Trgsw.rowB i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j => (E (Trgsw.rowB i) j : ZMod (2 ^ q))) +
          C ((μm * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q))))

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `mask()` is `2^q - 1`. -/
private theorem torusMask_eq {w q : ℕ} (hq : q ≤ w) : (2 ^ w - 1) >>> (w - q) = 2 ^ q - 1 := by
  rw [Nat.shiftRight_eq_div_pow]
  have hw : 2 ^ w = 2 ^ q * 2 ^ (w - q) := by rw [← pow_add]; congr 1; omega
  have h1 := Nat.one_le_two_pow (n := q)
  have h2 := Nat.one_le_two_pow (n := w - q)
  apply Nat.div_eq_of_lt_le
  · rw [Nat.sub_mul, one_mul, ← hw]; exact Nat.sub_le_sub_left h2 _
  · rw [Nat.sub_add_cancel h1, ← hw]; exact Nat.sub_lt (Nat.two_pow_pos w) Nat.one_pos

private theorem toPoly_addAtZero [NeZero N] (p : Fin N → R) (m : R) :
    toPoly (addAtZero p m) = toPoly p + C m := by
  have h : addAtZero p m = p + Pi.single 0 m := by
    funext i
    by_cases hi : i = 0
    · subst hi; simp [addAtZero]
    · simp [addAtZero, hi]
  rw [h, toPoly_add]
  congr 1
  rw [toPoly, Finset.sum_eq_single (0 : Fin N)]
  · simp
  · intro i _ hi; simp [hi]
  · simp

private theorem trlwePhase_row [NeZero N] (s a e : Fin N → R) (ma mb : R) :
    trlwePhase s
        ⟨addAtZero (trlweEncrypt s a e 0).a ma, addAtZero (trlweEncrypt s a e 0).b mb⟩ =
      Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly e + C mb - C ma * toPoly s) := by
  have hb : Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly (trlweEncrypt s a e 0).b) =
      Ideal.Quotient.mk (negacyclicIdeal R N) (toPoly s * toPoly a + toPoly e) := by
    have h := schoolbookAddAssign_spec s a 0
    rw [trlweEncrypt, show (fun i => schoolbookAddAssign s a 0 i + e i) =
      schoolbookAddAssign s a 0 + e from rfl, toPoly_add, map_add, h, map_add, map_add]
    simp [toPoly]
  simp only [trlwePhase, toPoly_addAtZero, map_sub, map_add, map_mul, hb]
  simp only [trlweEncrypt]
  ring

private theorem addAtZero_zero [NeZero N] (p : Fin N → R) : addAtZero p 0 = p := by
  simp [addAtZero]

private theorem trlwePhase_addMessage [NeZero N] (s : Fin N → R) (c : Trlwe R N)
    (ma mb : R) :
    trlwePhase s ⟨addAtZero c.a ma, addAtZero c.b mb⟩ =
      trlwePhase s c + Ideal.Quotient.mk (negacyclicIdeal R N) (C mb - C ma * toPoly s) := by
  simp only [trlwePhase, toPoly_addAtZero, ← map_add]
  congr 1
  ring

private theorem trlwePhase_foldl (s : Fin N → R) {K : ℕ} (pk : Fin K → Trgsw R N l)
    (pick : Fin K → Bool) (r : Fin (2 * l)) (xs : List (Fin K)) (ct : Trgsw R N l) :
    trlwePhase s ((xs.foldl (fun ct i => if pick i then trgswAdd ct (pk i) else ct) ct) r) =
      trlwePhase s (ct r) +
        (xs.map (fun i => if pick i then trlwePhase s (pk i r) else 0)).sum := by
  induction xs generalizing ct with
  | nil => simp
  | cons i xs ih =>
    rw [List.foldl_cons, ih, List.map_cons, List.sum_cons]
    by_cases hp : pick i
    · simp only [hp, ↓reduceIte, trgswAdd, trlwePhase_add]
      ring
    · simp [hp]

private theorem trlwePhase_picked (s : Fin N → R) {K : ℕ} (pk : Fin K → Trgsw R N l)
    (pick : Fin K → Bool) (r : Fin (2 * l)) :
    trlwePhase s (((List.finRange K).foldl
        (fun ct i => if pick i then trgswAdd ct (pk i) else ct) (fun _ => ⟨0, 0⟩)) r) =
      ∑ i ∈ Finset.univ.filter (fun i => pick i), trlwePhase s (pk i r) := by
  rw [trlwePhase_foldl, Finset.sum_filter, Fin.sum_univ_def]
  simp [trlwePhase, toPoly]

private theorem trlwePhase_zero (s : Fin N → R) : trlwePhase s ⟨0, 0⟩ = 0 := by
  simp [trlwePhase, toPoly]

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `gadgetEntry` is `1 / B^(j + 1)` on the torus, `B = 2^b`: as a numerator
over `2^q`, `2^(q - b * (j + 1))` modulo `2^q`. That this is `1 / B^(j + 1)`
needs `b * (j + 1) ≤ q`, which the C++ checks for every row
with the `static_assert(Torus::qbit >= Bbit * l)` in the TRGSW's `+=`. -/
theorem gadgetEntry_eq {word wide q b j : ℕ} (hq : q ≤ word) (hw : word ≤ wide) :
    gadgetEntry word wide q b j = 2 ^ (q - b * (j + 1)) % 2 ^ q := by
  rw [gadgetEntry, torusMask_eq hq, Nat.and_two_pow_sub_one_eq_mod,
    Nat.mod_mod_of_dvd _ (Nat.pow_dvd_pow 2 hq),
    Nat.mod_mod_of_dvd _ (Nat.pow_dvd_pow 2 (hq.trans hw)), Nat.shiftLeft_eq, one_mul]

/-- Under the secret `s`, row `j` of `trgswEncrypt` has phase `e_j - m * s`,
with `e_j` its noise and `m = pt0 * 2^(q - b * (j + 1))`, `pt0 / B^(j + 1)` on
the torus. -/
theorem trlwePhase_trgswEncrypt_rowA [NeZero N] {word wide q b : ℕ} (hq : q ≤ word)
    (hw : word ≤ wide) (s : Fin N → ZMod (2 ^ q)) (a e : Fin (2 * l) → Fin N → ZMod (2 ^ q))
    (pt0 : ℕ) (j : Fin l) :
    trlwePhase s (trgswEncrypt word wide q b s a e pt0 (Trgsw.rowA j)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (e (Trgsw.rowA j)) -
          C ((pt0 * 2 ^ (q - b * (j + 1)) : ℕ) : ZMod (2 ^ q)) * toPoly s) := by
  have h : ((Trgsw.rowA j : Fin (2 * l)) : ℕ) < l := by simp [Trgsw.rowA]
  have hm : (pt0 : ZMod (2 ^ q)) * (gadgetEntry word wide q b j : ZMod (2 ^ q)) =
      ((pt0 * 2 ^ (q - b * (j + 1)) : ℕ) : ZMod (2 ^ q)) := by
    rw [gadgetEntry_eq hq hw, ZMod.natCast_mod, Nat.cast_mul]
  simp only [trgswEncrypt, addGadgetMultiple, h, ↓reduceIte]
  rw [← addAtZero_zero (trlweEncrypt s _ _ 0).b, trlwePhase_row]
  simp only [Trgsw.rowA, hm, map_zero, add_zero]

/-- Under the secret `s`, row `l + j` of `trgswEncrypt` has phase `e_(l + j) + m`,
with `e_(l + j)` its noise and `m = pt0 * 2^(q - b * (j + 1))`,
`pt0 / B^(j + 1)` on the torus. -/
theorem trlwePhase_trgswEncrypt_rowB [NeZero N] {word wide q b : ℕ} (hq : q ≤ word)
    (hw : word ≤ wide) (s : Fin N → ZMod (2 ^ q)) (a e : Fin (2 * l) → Fin N → ZMod (2 ^ q))
    (pt0 : ℕ) (j : Fin l) :
    trlwePhase s (trgswEncrypt word wide q b s a e pt0 (Trgsw.rowB j)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (e (Trgsw.rowB j)) + C ((pt0 * 2 ^ (q - b * (j + 1)) : ℕ) : ZMod (2 ^ q))) := by
  have h : ¬((Trgsw.rowB j : Fin (2 * l)) : ℕ) < l := by simp [Trgsw.rowB]
  have hj : ((Trgsw.rowB j : Fin (2 * l)) : ℕ) - l = j := by simp [Trgsw.rowB]
  have hm : (pt0 : ZMod (2 ^ q)) * (gadgetEntry word wide q b j : ZMod (2 ^ q)) =
      ((pt0 * 2 ^ (q - b * (j + 1)) : ℕ) : ZMod (2 ^ q)) := by
    rw [gadgetEntry_eq hq hw, ZMod.natCast_mod, Nat.cast_mul]
  simp only [trgswEncrypt, addGadgetMultiple, h, ↓reduceIte, hj]
  rw [← addAtZero_zero (trlweEncrypt s _ _ 0).a, trlwePhase_row]
  simp only [hm, C_0, zero_mul, sub_zero]

/-- With the noise `E` integers, `trgswEncrypt` of `μm` is a TRGSW of `μm` under
the secret `s` with noise `E` (`IsTrgsw`). -/
theorem trgswEncrypt_isTrgsw [NeZero N] {word wide q b : ℕ} (hq : q ≤ word)
    (hw : word ≤ wide) (s : Fin N → ℤ) (a : Fin (2 * l) → Fin N → ZMod (2 ^ q))
    (E : Fin (2 * l) → Fin N → ℤ) (μm : ℕ) :
    IsTrgsw b s μm E
      (trgswEncrypt word wide q b (fun k => (s k : ZMod (2 ^ q))) a
        (fun r k => (E r k : ZMod (2 ^ q))) μm) :=
  ⟨trlwePhase_trgswEncrypt_rowA hq hw _ _ _ _, trlwePhase_trgswEncrypt_rowB hq hw _ _ _ _⟩

/-- Under the secret `s`, row `j` of `trgswPublicEncrypt` has phase the sum of
the phases of row `j` of the picked samples, minus `m * s`, with
`m = pt0 * 2^(q - b * (j + 1))`, `pt0 / B^(j + 1)` on the torus. -/
theorem trlwePhase_trgswPublicEncrypt_rowA [NeZero N] {K word wide q b : ℕ} (hq : q ≤ word)
    (hw : word ≤ wide) (s : Fin N → ZMod (2 ^ q)) (pk : Fin K → Trgsw (ZMod (2 ^ q)) N l)
    (pick : Fin K → Bool) (pt0 : ℕ) (j : Fin l) :
    trlwePhase s (trgswPublicEncrypt word wide q b pk pick pt0 (Trgsw.rowA j)) =
      ∑ i ∈ Finset.univ.filter (fun i => pick i), trlwePhase s (pk i (Trgsw.rowA j)) -
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (C ((pt0 * 2 ^ (q - b * (j + 1)) : ℕ) : ZMod (2 ^ q)) * toPoly s) := by
  have h : ((Trgsw.rowA j : Fin (2 * l)) : ℕ) < l := by simp [Trgsw.rowA]
  have hm : (pt0 : ZMod (2 ^ q)) * (gadgetEntry word wide q b j : ZMod (2 ^ q)) =
      ((pt0 * 2 ^ (q - b * (j + 1)) : ℕ) : ZMod (2 ^ q)) := by
    rw [gadgetEntry_eq hq hw, ZMod.natCast_mod, Nat.cast_mul]
  simp only [trgswPublicEncrypt, addGadgetMultiple, h, ↓reduceIte]
  rw [← addAtZero_zero (Trlwe.b _), trlwePhase_addMessage, trlwePhase_picked]
  simp only [Trgsw.rowA, hm, map_zero, sub_eq_add_neg]
  rw [zero_add, map_neg]

/-- Under the secret `s`, row `l + j` of `trgswPublicEncrypt` has phase the sum
of the phases of row `l + j` of the picked samples, plus `m`, with
`m = pt0 * 2^(q - b * (j + 1))`, `pt0 / B^(j + 1)` on the torus. -/
theorem trlwePhase_trgswPublicEncrypt_rowB [NeZero N] {K word wide q b : ℕ} (hq : q ≤ word)
    (hw : word ≤ wide) (s : Fin N → ZMod (2 ^ q)) (pk : Fin K → Trgsw (ZMod (2 ^ q)) N l)
    (pick : Fin K → Bool) (pt0 : ℕ) (j : Fin l) :
    trlwePhase s (trgswPublicEncrypt word wide q b pk pick pt0 (Trgsw.rowB j)) =
      ∑ i ∈ Finset.univ.filter (fun i => pick i), trlwePhase s (pk i (Trgsw.rowB j)) +
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (C ((pt0 * 2 ^ (q - b * (j + 1)) : ℕ) : ZMod (2 ^ q))) := by
  have h : ¬((Trgsw.rowB j : Fin (2 * l)) : ℕ) < l := by simp [Trgsw.rowB]
  have hj : ((Trgsw.rowB j : Fin (2 * l)) : ℕ) - l = j := by simp [Trgsw.rowB]
  have hm : (pt0 : ZMod (2 ^ q)) * (gadgetEntry word wide q b j : ZMod (2 ^ q)) =
      ((pt0 * 2 ^ (q - b * (j + 1)) : ℕ) : ZMod (2 ^ q)) := by
    rw [gadgetEntry_eq hq hw, ZMod.natCast_mod, Nat.cast_mul]
  simp only [trgswPublicEncrypt, addGadgetMultiple, h, ↓reduceIte, hj]
  rw [← addAtZero_zero (Trlwe.a _), trlwePhase_addMessage, trlwePhase_picked]
  simp only [hm, map_zero, zero_mul, sub_zero]

end Torqus

end
