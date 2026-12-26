/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Gadget
public import TorqusProofs.PolyMul
public import TorqusProofs.Trgsw

/-!
# The external product

`ExternalProduct::exec_impl`, for any polynomial multiplication that meets the
contract of `PolyMul.lean`: the phase of the product is the sum of the
phases of the TRGSW's rows, weighted by the digits of the TRLWE. With a TRGSW
of `μ`, it is `μ` times the TRLWE's phase, plus the rows' noise weighted by
the digits, plus `μ` times the decomposition's rounding error.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {N l : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare each definition with
`include/tfhe/operation/bootstrap/primitives/external_product.hpp` and
`include/tfhe/structure/gadget/gadget_repr.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- Digit polynomial `i` of `GadgetRepr(poly)` for a `ModTorus<q, Word>`, `word`
the width of `Word`: coefficient `j` is digit `i` of `poly[j]`. `(p j).val` is
`static_cast<TorusWord>(coeff)`.

```cpp
for (size_t j = 0; j < N; ++j) {
  const auto coeff = static_cast<Torus>(poly[j]);
  for (size_t i = 0; i < l; ++i) {
    repr_[i][j] = gadget_repr_detail::balanced::gadget_digit<Decomp>(coeff, i);
  }
}
``` -/
def gadgetRepr (word q B l : ℕ) (p : Fin N → ZMod (2 ^ q)) (i : ℕ) : Fin N → ℤ :=
  fun j => gadgetDigit word q B l (p j).val i

/-- `ExternalProduct::exec_impl<PolyMul>(trgsw, trlwe)` for a `ModTorus<q, Word>`
and base `B`, `word` the width of `Word`. The C++ `trgsw` holds each row as
`PolyMul::forward` made it (`bootstrap_key::prepare`); `trgsw` here is the
TRGSW before that, and `P.forwardRhs` is applied to its rows. `GadgetTRLWE`
is `GadgetRepr` of `trlwe.a()` and of `trlwe.b()`. The pair is `acc_a` and
`acc_b`.

```cpp
GadgetTRLWE<Rlwe, Decomp> gadget(trlwe);
typename traits::template accumulator_type<Torus, N> acc_a{};
typename traits::template accumulator_type<Torus, N> acc_b{};
for (size_t i = 0; i < l; ++i) {
  decltype(auto) digit_a = traits::forward(gadget.a()[i]);
  decltype(auto) digit_b = traits::forward(gadget.b()[i]);
  acc_a += traits::multiply(digit_a, trgsw[i].a());
  acc_a += traits::multiply(digit_b, trgsw[l + i].a());
  acc_b += traits::multiply(digit_a, trgsw[i].b());
  acc_b += traits::multiply(digit_b, trgsw[l + i].b());
}
return TRLWE<Torus, N>(traits::inverse(acc_a), traits::inverse(acc_b));
``` -/
def externalProduct (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N) (word B l : ℕ)
    (trgsw : Trgsw (ZMod (2 ^ q)) N l) (c : Trlwe (ZMod (2 ^ q)) N) : Trlwe (ZMod (2 ^ q)) N :=
  let acc := (List.finRange l).foldl
    (fun (acc : P.Acc × P.Acc) (i : Fin l) =>
      let digitA := P.forwardLhs (fun j => (gadgetRepr word q B l c.a i j : ZMod (2 ^ q)))
      let digitB := P.forwardLhs (fun j => (gadgetRepr word q B l c.b i j : ZMod (2 ^ q)))
      (P.mulAdd (P.mulAdd acc.1 digitA (P.forwardRhs (trgsw (Trgsw.rowA i)).a)) digitB
          (P.forwardRhs (trgsw (Trgsw.rowB i)).a),
        P.mulAdd (P.mulAdd acc.2 digitA (P.forwardRhs (trgsw (Trgsw.rowA i)).b)) digitB
          (P.forwardRhs (trgsw (Trgsw.rowB i)).b)))
    (P.zero, P.zero)
  ⟨P.inverse acc.1, P.inverse acc.2⟩

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

private theorem foldl_prod {α ι κ : Type*} (G : α → κ → α) (fA fB : ι → List κ)
    (xs : List ι) (x y : α) :
    xs.foldl (fun acc i => ((fA i).foldl G acc.1, (fB i).foldl G acc.2)) (x, y) =
      ((xs.flatMap fA).foldl G x, (xs.flatMap fB).foldl G y) := by
  induction xs generalizing x y with
  | nil => rfl
  | cons i xs ih => simp only [List.foldl_cons, ih, List.flatMap_cons, List.foldl_append]

private theorem length_flatMap_two {ι κ : Type*} (f g : ι → κ) (xs : List ι) :
    (xs.flatMap (fun i => [f i, g i])).length = 2 * xs.length := by
  induction xs with
  | nil => rfl
  | cons i xs ih => simp only [List.flatMap_cons, List.length_append, ih, List.length_cons,
      List.length_nil]; ring

private theorem sum_flatMap_two {ι κ M : Type*} [AddCommMonoid M] (h : κ → M) (f g : ι → κ)
    (xs : List ι) :
    ((xs.flatMap (fun i => [f i, g i])).map h).sum = (xs.map (fun i => h (f i) + h (g i))).sum := by
  induction xs with
  | nil => rfl
  | cons i xs ih => simp only [List.flatMap_cons, List.map_append, List.sum_append, ih,
      List.map_cons, List.sum_cons, List.map_nil, List.sum_nil, add_zero]

theorem gadgetDigit_abs_le {word q B b l : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b)
    (hl : b * l ≤ q) (hq : q ≤ word) (v i : ℕ) :
    |gadgetDigit word q B l v i| ≤ ((B / 2 : ℕ) : ℤ) := by
  have h := gadgetDigit_mem hB hb hl hq v i
  have h2 : ((B / 2 : ℕ) : ℤ) * 2 = B := by
    subst hB
    obtain ⟨c, rfl⟩ : ∃ c, b = c + 1 := ⟨b - 1, by omega⟩
    push_cast [pow_succ, Nat.mul_div_cancel _ (by norm_num : 0 < 2)]
    ring
  rw [abs_le]
  constructor <;> linarith [h.1, h.2]

private theorem toPoly_sum {ι : Type*} {R : Type*} [CommRing R] (s : Finset ι)
    (f : ι → Fin N → R) : toPoly (fun j => ∑ i ∈ s, f i j) = ∑ i ∈ s, toPoly (f i) := by
  simp only [toPoly, map_sum, Finset.sum_mul]
  exact Finset.sum_comm

private theorem toPoly_smul {R : Type*} [CommRing R] (x : R) (f : Fin N → R) :
    toPoly (fun j => x * f j) = C x * toPoly f := by
  simp only [toPoly, map_mul, Finset.mul_sum, mul_assoc]

/-- The digits of `p`, weighted `2^(q - b * (i + 1))`, give `p` up to an error of
at most `2^(q - b * l) / 2` in each coefficient. -/
private theorem gadgetRepr_reconstruct_eq (word q B b l : ℕ) (p : Fin N → ZMod (2 ^ q)) :
    ∑ i : Fin l, C ((2 : ZMod (2 ^ q)) ^ (q - b * (i + 1))) *
        toPoly (fun j => (gadgetRepr word q B l p i j : ZMod (2 ^ q))) =
      toPoly p + toPoly (fun j => (gadgetDigitRound word q B b l (p j).val : ZMod (2 ^ q))) := by
  have h : ∀ j, ∑ i : Fin l, (2 : ZMod (2 ^ q)) ^ (q - b * (i + 1)) *
      (gadgetRepr word q B l p i j : ZMod (2 ^ q)) =
        p j + (gadgetDigitRound word q B b l (p j).val : ZMod (2 ^ q)) := by
    intro j
    have hc' : ((∑ i ∈ Finset.range l, gadgetDigit word q B l (p j).val i *
        2 ^ (q - b * (i + 1)) : ℤ) : ZMod (2 ^ q)) =
        (((p j).val : ℤ) + gadgetDigitRound word q B b l (p j).val : ℤ) :=
      (ZMod.intCast_eq_intCast_iff _ _ _).mpr
        (by exact_mod_cast gadgetDigitRound_spec word q B b l _)
    push_cast at hc'
    rw [ZMod.natCast_val, ZMod.cast_id', id] at hc'
    rw [Fin.sum_univ_eq_sum_range (fun i => (2 : ZMod (2 ^ q)) ^ (q - b * (i + 1)) *
      (gadgetRepr word q B l p i j : ZMod (2 ^ q))) l, ← hc']
    exact Finset.sum_congr rfl (fun i _ => mul_comm _ _)
  simp only [← toPoly_smul, ← toPoly_sum, h]
  exact toPoly_add p _

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- For a `P` that meets the contract for the `2 * l` products of each sum,
whose digits are at most `B / 2` in absolute value (the C++'s `static_assert`
on `can_accumulate`), the phase of the external product is the sum over `i`
of digit polynomial `i` of `trlwe.a()` times the phase of row `i`, and digit
polynomial `i` of `trlwe.b()` times the phase of row `l + i`. -/
theorem trlwePhase_externalProduct {word q B b : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b)
    (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
    (hP : P.Sums (2 * l) (B / 2)) (s : Fin N → ZMod (2 ^ q)) (trgsw : Trgsw (ZMod (2 ^ q)) N l)
    (c : Trlwe (ZMod (2 ^ q)) N) :
    trlwePhase s (externalProduct q P word B l trgsw c) =
      ∑ i : Fin l,
        (Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
            (toPoly (fun j => (gadgetRepr word q B l c.a i j : ZMod (2 ^ q)))) *
          trlwePhase s (trgsw (Trgsw.rowA i)) +
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
            (toPoly (fun j => (gadgetRepr word q B l c.b i j : ZMod (2 ^ q)))) *
          trlwePhase s (trgsw (Trgsw.rowB i))) := by
  set D : Fin l → (Fin N → ZMod (2 ^ q)) → Fin N → ℤ := fun i p => gadgetRepr word q B l p i
  set G : P.Acc → (Fin N → ℤ) × (Fin N → ZMod (2 ^ q)) → P.Acc := fun acc p =>
    P.mulAdd acc (P.forwardLhs (fun j => (p.1 j : ZMod (2 ^ q)))) (P.forwardRhs p.2)
  have hfold : externalProduct q P word B l trgsw c =
      ⟨P.sum ((List.finRange l).flatMap
          (fun i => [(D i c.a, (trgsw (Trgsw.rowA i)).a), (D i c.b, (trgsw (Trgsw.rowB i)).a)])),
        P.sum ((List.finRange l).flatMap
          (fun i =>
            [(D i c.a, (trgsw (Trgsw.rowA i)).b), (D i c.b, (trgsw (Trgsw.rowB i)).b)]))⟩ := by
    set fA : Fin l → List ((Fin N → ℤ) × (Fin N → ZMod (2 ^ q))) :=
      fun i => [(D i c.a, (trgsw (Trgsw.rowA i)).a), (D i c.b, (trgsw (Trgsw.rowB i)).a)]
    set fB : Fin l → List ((Fin N → ℤ) × (Fin N → ZMod (2 ^ q))) :=
      fun i => [(D i c.a, (trgsw (Trgsw.rowA i)).b), (D i c.b, (trgsw (Trgsw.rowB i)).b)]
    have h := foldl_prod G fA fB (List.finRange l) P.zero P.zero
    calc externalProduct q P word B l trgsw c
        = ⟨P.inverse ((List.finRange l).foldl
              (fun acc i => ((fA i).foldl G acc.1, (fB i).foldl G acc.2)) (P.zero, P.zero)).1,
            P.inverse ((List.finRange l).foldl
              (fun acc i => ((fA i).foldl G acc.1, (fB i).foldl G acc.2)) (P.zero, P.zero)).2⟩ :=
          rfl
      _ = _ := by rw [h]; rfl
  have hbound : ∀ (f : Fin l → Fin N → ZMod (2 ^ q)) (g : Fin l → Fin N → ZMod (2 ^ q)),
      ∀ p ∈ (List.finRange l).flatMap (fun i => [(D i c.a, f i), (D i c.b, g i)]),
        ∀ j, |p.1 j| ≤ ((B / 2 : ℕ) : ℤ) := by
    intro f g p hp j
    simp only [List.mem_flatMap, List.mem_cons, List.not_mem_nil, or_false] at hp
    obtain ⟨i, _, rfl | rfl⟩ := hp <;> exact gadgetDigit_abs_le hB hb hl hq _ _
  have hlen : ∀ (f : Fin l → Fin N → ZMod (2 ^ q)) (g : Fin l → Fin N → ZMod (2 ^ q)),
      ((List.finRange l).flatMap (fun i => [(D i c.a, f i), (D i c.b, g i)])).length ≤ 2 * l := by
    intro f g
    rw [length_flatMap_two (fun i => (D i c.a, f i)) (fun i => (D i c.b, g i)),
      List.length_finRange]
  rw [hfold, trlwePhase, map_sub, map_mul,
    hP _ (hlen _ _) (by exact_mod_cast hbound _ _), hP _ (hlen _ _) (by exact_mod_cast hbound _ _),
    sum_flatMap_two, sum_flatMap_two, ← Fin.sum_univ_def, ← Fin.sum_univ_def, Finset.mul_sum,
    ← Finset.sum_sub_distrib]
  refine Finset.sum_congr rfl (fun i _ => ?_)
  simp only [trlwePhase, map_sub, map_mul, D]
  ring

/-- With a TRGSW of `μ`, whose row `i` has phase `E_i - m_i * s` and row `l + i`
phase `E_(l + i) + m_i`, `m_i = μ * 2^(q - b * (i + 1))` (`μ / B^(i + 1)` on
the torus, as `trlwePhase_trgswEncrypt_rowA` and `_rowB` give), the phase of
the external product is `μ` times the TRLWE's phase, plus the rows' noise
weighted by the digits, plus `μ * (ε_b - s * ε_a)`, with `ε_a` and `ε_b` the
decomposition's rounding error `gadgetDigitRound` in each coefficient of
`trlwe.a()` and `trlwe.b()`. -/
theorem trlwePhase_externalProduct_trgsw_eq {word q B b μ : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b)
    (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
    (hP : P.Sums (2 * l) (B / 2)) (s : Fin N → ZMod (2 ^ q)) (trgsw : Trgsw (ZMod (2 ^ q)) N l)
    (c : Trlwe (ZMod (2 ^ q)) N) (E : Fin (2 * l) → Fin N → ZMod (2 ^ q))
    (hA : ∀ i : Fin l, trlwePhase s (trgsw (Trgsw.rowA i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (E (Trgsw.rowA i)) -
          C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)) * toPoly s))
    (hR : ∀ i : Fin l, trlwePhase s (trgsw (Trgsw.rowB i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (E (Trgsw.rowB i)) + C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)))) :
    trlwePhase s (externalProduct q P word B l trgsw c) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N) (C (μ : ZMod (2 ^ q))) *
          trlwePhase s c +
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (∑ i : Fin l,
            (toPoly (fun j => (gadgetRepr word q B l c.a i j : ZMod (2 ^ q))) *
                toPoly (E (Trgsw.rowA i)) +
              toPoly (fun j => (gadgetRepr word q B l c.b i j : ZMod (2 ^ q))) *
                toPoly (E (Trgsw.rowB i)))) +
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (C (μ : ZMod (2 ^ q)) *
            (toPoly (fun j => (gadgetDigitRound word q B b l (c.b j).val : ZMod (2 ^ q))) -
              toPoly s *
                toPoly (fun j => (gadgetDigitRound word q B b l (c.a j).val : ZMod (2 ^ q))))) := by
  have hra := gadgetRepr_reconstruct_eq (l := l) word q B b c.a
  have hrb := gadgetRepr_reconstruct_eq (l := l) word q B b c.b
  set Da : Fin l → (ZMod (2 ^ q))[X] :=
    fun i => toPoly (fun j => (gadgetRepr word q B l c.a i j : ZMod (2 ^ q)))
  set Db : Fin l → (ZMod (2 ^ q))[X] :=
    fun i => toPoly (fun j => (gadgetRepr word q B l c.b i j : ZMod (2 ^ q)))
  have hm : ∀ i : Fin l, C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)) =
      C (μ : ZMod (2 ^ q)) * C ((2 : ZMod (2 ^ q)) ^ (q - b * (i + 1))) := by
    intro i; push_cast; rw [C_mul]
  have key : ∀ (D : Fin l → (ZMod (2 ^ q))[X]) (p : (ZMod (2 ^ q))[X]),
      ∑ i : Fin l, C ((2 : ZMod (2 ^ q)) ^ (q - b * (i + 1))) * D i = p →
      ∑ i : Fin l, C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)) * D i =
        C (μ : ZMod (2 ^ q)) * p := by
    intro D p h
    rw [← h, Finset.mul_sum]
    exact Finset.sum_congr rfl (fun i _ => by rw [hm]; ring)
  have ka := key Da _ hra
  have kb := key Db _ hrb
  rw [trlwePhase_externalProduct hB hb hl hq P hP]
  simp only [hA, hR]
  rw [trlwePhase]
  simp only [← map_mul, ← map_add, ← map_sum]
  congr 1
  have hsplit : ∑ i : Fin l, (Da i * (toPoly (E (Trgsw.rowA i)) -
        C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)) * toPoly s) +
        Db i * (toPoly (E (Trgsw.rowB i)) + C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)))) =
      ∑ i : Fin l, (Da i * toPoly (E (Trgsw.rowA i)) + Db i * toPoly (E (Trgsw.rowB i))) +
        ∑ i : Fin l, C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)) * Db i -
        toPoly s * ∑ i : Fin l, C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)) * Da i := by
    rw [Finset.mul_sum, ← Finset.sum_add_distrib, ← Finset.sum_sub_distrib]
    exact Finset.sum_congr rfl (fun i _ => by ring)
  rw [hsplit, ka, kb]
  ring


/-- With a TRGSW of `μ`, whose row `i` has phase `E_i - m_i * s` and row `l + i`
phase `E_(l + i) + m_i`, `m_i = μ * 2^(q - b * (i + 1))` (`μ / B^(i + 1)` on
the torus, as `trlwePhase_trgswEncrypt_rowA` and `_rowB` give), the phase of
the external product is `μ` times the TRLWE's phase, plus the rows' noise
weighted by the digits, plus `μ * (ε_b - s * ε_a)`, with `ε_a` and `ε_b` the
decomposition's rounding error in each coefficient of `trlwe.a()` and
`trlwe.b()`, at most `2^(q - b * l) / 2`, `1 / (2 * B^l)` on the torus. -/
theorem trlwePhase_externalProduct_trgsw {word q B b μ : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b)
    (hl : b * l ≤ q) (hq : q ≤ word) (P : PolyMul (ZMod (2 ^ q)) N)
    (hP : P.Sums (2 * l) (B / 2)) (s : Fin N → ZMod (2 ^ q)) (trgsw : Trgsw (ZMod (2 ^ q)) N l)
    (c : Trlwe (ZMod (2 ^ q)) N) (E : Fin (2 * l) → Fin N → ZMod (2 ^ q))
    (hA : ∀ i : Fin l, trlwePhase s (trgsw (Trgsw.rowA i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (E (Trgsw.rowA i)) -
          C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)) * toPoly s))
    (hR : ∀ i : Fin l, trlwePhase s (trgsw (Trgsw.rowB i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (E (Trgsw.rowB i)) + C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)))) :
    ∃ εa εb : Fin N → ℤ, (∀ j, 2 * |εa j| ≤ 2 ^ (q - b * l)) ∧
      (∀ j, 2 * |εb j| ≤ 2 ^ (q - b * l)) ∧
      trlwePhase s (externalProduct q P word B l trgsw c) =
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N) (C (μ : ZMod (2 ^ q))) *
            trlwePhase s c +
          Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
            (∑ i : Fin l,
              (toPoly (fun j => (gadgetRepr word q B l c.a i j : ZMod (2 ^ q))) *
                  toPoly (E (Trgsw.rowA i)) +
                toPoly (fun j => (gadgetRepr word q B l c.b i j : ZMod (2 ^ q))) *
                  toPoly (E (Trgsw.rowB i)))) +
          Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
            (C (μ : ZMod (2 ^ q)) * (toPoly (fun j => (εb j : ZMod (2 ^ q))) -
              toPoly s * toPoly (fun j => (εa j : ZMod (2 ^ q))))) := by
  refine ⟨fun j => gadgetDigitRound word q B b l (c.a j).val,
    fun j => gadgetDigitRound word q B b l (c.b j).val,
    fun j => gadgetDigitRound_abs hB hb hl hq _, fun j => gadgetDigitRound_abs hB hb hl hq _, ?_⟩
  exact trlwePhase_externalProduct_trgsw_eq hB hb hl hq P hP s trgsw c E hA hR

end Torqus

end
