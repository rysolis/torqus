/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.ExternalProductBound

/-!
# CMux

`CMux::exec_impl`: with a TRGSW of `μ`, `0` or `1`, the phase of the output is
the phase of `cand0` if `μ = 0` and of `cand1` if `μ = 1`, plus the external
product's error, at most `2 * l * N * (B / 2) * β + μ * (1 + N) * ε` in each
coefficient as in `ExternalProductBound.lean`.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {N l : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare the definition with
`include/tfhe/operation/bootstrap/primitives/cmux.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `CMux::exec_impl(bk, cand0, cand1)` with `ExternalProduct` and a polynomial
multiplication `P`: `externalProduct` of `cand1 - cand0`, then `cand0` added.

```cpp
return leveled::Add<Rlwe>::exec_impl(
    ExtProd<Rlwe, Decomp>::exec_impl(
        bk, leveled::Sub<Rlwe>::exec_impl(cand1, cand0)),
    cand0);
``` -/
def cmux (q : ℕ) (P : PolyMul (ZMod (2 ^ q)) N) (word B l : ℕ)
    (bk : Trgsw (ZMod (2 ^ q)) N l) (cand0 cand1 : Trlwe (ZMod (2 ^ q)) N) :
    Trlwe (ZMod (2 ^ q)) N :=
  trlweAdd (externalProduct q P word B l bk (trlweSub cand1 cand0)) cand0

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- With `bk` a TRGSW of `μ ≤ 1` as in `trlwePhase_externalProduct_err`, the
phase of `CMux` is the phase of `cand0` if `μ = 0` and of `cand1` if `μ = 1`,
plus the external product's error on `cand1 - cand0`,
`extProdNoise + μ * extProdRound`. -/
theorem trlwePhase_cmux_err {word q B b μ : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b)
    (hl : b * l ≤ q) (hq : q ≤ word) (hμ : μ ≤ 1) (P : PolyMul (ZMod (2 ^ q)) N)
    (hP : P.Sums (2 * l) (B / 2)) (s : Fin N → ℤ)
    (bk : Trgsw (ZMod (2 ^ q)) N l) (cand0 cand1 : Trlwe (ZMod (2 ^ q)) N)
    (E : Fin (2 * l) → Fin N → ℤ)
    (hA : ∀ i : Fin l, trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk (Trgsw.rowA i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j => (E (Trgsw.rowA i) j : ZMod (2 ^ q))) -
          C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)) *
            toPoly (fun j => (s j : ZMod (2 ^ q)))))
    (hR : ∀ i : Fin l, trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk (Trgsw.rowB i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j => (E (Trgsw.rowB i) j : ZMod (2 ^ q))) +
          C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)))) :
    trlwePhase (fun j => (s j : ZMod (2 ^ q))) (cmux q P word B l bk cand0 cand1) =
      trlwePhase (fun j => (s j : ZMod (2 ^ q))) (if μ = 0 then cand0 else cand1) +
        Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
          (toPoly (fun j => ((extProdNoise word q B l (trlweSub cand1 cand0) E j +
            μ * extProdRound word q B b l s (trlweSub cand1 cand0) j : ℤ) : ZMod (2 ^ q)))) := by
  rw [cmux, trlwePhase_add, trlwePhase_externalProduct_err hB hb hl hq P hP s bk
    (trlweSub cand1 cand0) E hA hR, trlwePhase_sub]
  interval_cases μ
  · simp only [Nat.cast_zero, map_zero, zero_mul, zero_add, ↓reduceIte]
    ring
  · simp only [Nat.cast_one, map_one, one_mul, one_ne_zero, ↓reduceIte]
    ring

/-- With `bk` a TRGSW of `μ ≤ 1` as in `trlwePhase_externalProduct_bound`, the
phase of `CMux` is the phase of `cand0` if `μ = 0` and of `cand1` if `μ = 1`,
plus an integer error `err` with
`|err j| ≤ 2 * l * N * (B / 2) * β + μ * (1 + N) * (2^(q - b * l) / 2)`. -/
theorem trlwePhase_cmux {word q B b μ β : ℕ} (hB : B = 2 ^ b) (hb : 1 ≤ b)
    (hl : b * l ≤ q) (hq : q ≤ word) (hμ : μ ≤ 1) (P : PolyMul (ZMod (2 ^ q)) N)
    (hP : P.Sums (2 * l) (B / 2)) (s : Fin N → ℤ) (hs : ∀ j, |s j| ≤ 1)
    (bk : Trgsw (ZMod (2 ^ q)) N l) (cand0 cand1 : Trlwe (ZMod (2 ^ q)) N)
    (E : Fin (2 * l) → Fin N → ℤ) (hE : ∀ r j, |E r j| ≤ β)
    (hA : ∀ i : Fin l, trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk (Trgsw.rowA i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j => (E (Trgsw.rowA i) j : ZMod (2 ^ q))) -
          C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)) *
            toPoly (fun j => (s j : ZMod (2 ^ q)))))
    (hR : ∀ i : Fin l, trlwePhase (fun j => (s j : ZMod (2 ^ q))) (bk (Trgsw.rowB i)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun j => (E (Trgsw.rowB i) j : ZMod (2 ^ q))) +
          C ((μ * 2 ^ (q - b * (i + 1)) : ℕ) : ZMod (2 ^ q)))) :
    ∃ err : Fin N → ℤ,
      (∀ j, |err j| ≤ 2 * l * N * ((B / 2 : ℕ) : ℤ) * β +
        μ * (1 + N) * ((2 ^ (q - b * l) / 2 : ℕ) : ℤ)) ∧
      trlwePhase (fun j => (s j : ZMod (2 ^ q))) (cmux q P word B l bk cand0 cand1) =
        trlwePhase (fun j => (s j : ZMod (2 ^ q))) (if μ = 0 then cand0 else cand1) +
          Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
            (toPoly (fun j => (err j : ZMod (2 ^ q)))) := by
  obtain ⟨err, hbound, heq⟩ := trlwePhase_externalProduct_bound hB hb hl hq P hP s hs bk
    (trlweSub cand1 cand0) E hE hA hR
  refine ⟨err, hbound, ?_⟩
  rw [cmux, trlwePhase_add, heq, trlwePhase_sub]
  interval_cases μ
  · simp only [Nat.cast_zero, map_zero, zero_mul, zero_add, ↓reduceIte]
    ring
  · simp only [Nat.cast_one, map_one, one_mul, one_ne_zero, ↓reduceIte]
    ring

end Torqus

end
