/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Trgsw

/-!
# The bootstrap key

`bootstrap_key::generate`: TRGSW `i` of the key is `trgswEncrypt` of the LWE
secret's coefficient `i`, so `trlwePhase_trgswEncrypt_rowA` and `_rowB` give
the phases of its rows.
-/

@[expose] public section

namespace Torqus

open Polynomial

variable {N l : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare the definition with `include/tfhe/structure/key/bootstrap_key.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `bootstrap_key::generate<Lwe, Rlwe, Decomp>(cryptor, secret)` for a
`ModTorus<q, Word>` and a base `B = 2^b`: `cryptor.encrypt(Poly<rTorus, N>())`
is `trlwe::encrypt` of `0` under the TRLWE secret `s`, row `r` of TRGSW `i`
gets `a i r` from `randomize` and `e i r` as its noise, and `z i` is
`static_cast<raw_value_type>(secret[i])`.

```cpp
for (size_t i = 0; i < n; ++i) {
  for (size_t j = 0; j < l; ++j) {
    bk[i][j] = cryptor.encrypt(Poly<rTorus, N>());
    bk[i][l + j] = cryptor.encrypt(Poly<rTorus, N>());
  }
  bk[i] += static_cast<typename rTorus::raw_value_type>(secret[i]) *
           gadget::matrix<Decomp::B>;
}
``` -/
def bootstrapKeyGenerate [NeZero N] {n : ℕ} (word wide q b : ℕ) (s : Fin N → ZMod (2 ^ q))
    (a e : Fin n → Fin (2 * l) → Fin N → ZMod (2 ^ q)) (z : Fin n → ℕ) :
    Fin n → Trgsw (ZMod (2 ^ q)) N l :=
  fun i => addGadgetMultiple word wide q b (fun r => trlweEncrypt s (a i r) (e i r) 0) (z i)

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- TRGSW `i` of the bootstrap key is `trgswEncrypt` of `z i`, the LWE secret's
coefficient `i`, with the same rows. -/
theorem bootstrapKeyGenerate_eq [NeZero N] {n : ℕ} (word wide q b : ℕ)
    (s : Fin N → ZMod (2 ^ q)) (a e : Fin n → Fin (2 * l) → Fin N → ZMod (2 ^ q))
    (z : Fin n → ℕ) (i : Fin n) :
    bootstrapKeyGenerate word wide q b s a e z i =
      trgswEncrypt word wide q b s (a i) (e i) (z i) := by
  rfl

/-- With the rows' noise `E i r` integers, row `j` of TRGSW `i` has phase
`E i (rowA j) - z i * 2^(q - b * (j + 1)) * s` under the secret `s`, the form
`trlwePhase_blindRotate` takes for `hA`. -/
theorem trlwePhase_bootstrapKeyGenerate_rowA [NeZero N] {n word wide q b : ℕ} (hq : q ≤ word)
    (hw : word ≤ wide) (s : Fin N → ℤ) (a : Fin n → Fin (2 * l) → Fin N → ZMod (2 ^ q))
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) (z : Fin n → ℕ) (i : Fin n) (j : Fin l) :
    trlwePhase (fun k => (s k : ZMod (2 ^ q)))
        (bootstrapKeyGenerate word wide q b (fun k => (s k : ZMod (2 ^ q))) a
          (fun i r k => (E i r k : ZMod (2 ^ q))) z i (Trgsw.rowA j)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun k => (E i (Trgsw.rowA j) k : ZMod (2 ^ q))) -
          C ((z i * 2 ^ (q - b * (j + 1)) : ℕ) : ZMod (2 ^ q)) *
            toPoly (fun k => (s k : ZMod (2 ^ q)))) := by
  rw [bootstrapKeyGenerate_eq]
  exact trlwePhase_trgswEncrypt_rowA hq hw _ _ _ _ j

/-- With the rows' noise `E i r` integers, row `l + j` of TRGSW `i` has phase
`E i (rowB j) + z i * 2^(q - b * (j + 1))` under the secret `s`, the form
`trlwePhase_blindRotate` takes for `hR`. -/
theorem trlwePhase_bootstrapKeyGenerate_rowB [NeZero N] {n word wide q b : ℕ} (hq : q ≤ word)
    (hw : word ≤ wide) (s : Fin N → ℤ) (a : Fin n → Fin (2 * l) → Fin N → ZMod (2 ^ q))
    (E : Fin n → Fin (2 * l) → Fin N → ℤ) (z : Fin n → ℕ) (i : Fin n) (j : Fin l) :
    trlwePhase (fun k => (s k : ZMod (2 ^ q)))
        (bootstrapKeyGenerate word wide q b (fun k => (s k : ZMod (2 ^ q))) a
          (fun i r k => (E i r k : ZMod (2 ^ q))) z i (Trgsw.rowB j)) =
      Ideal.Quotient.mk (negacyclicIdeal (ZMod (2 ^ q)) N)
        (toPoly (fun k => (E i (Trgsw.rowB j) k : ZMod (2 ^ q))) +
          C ((z i * 2 ^ (q - b * (j + 1)) : ℕ) : ZMod (2 ^ q))) := by
  rw [bootstrapKeyGenerate_eq]
  exact trlwePhase_trgswEncrypt_rowB hq hw _ _ _ _ j

end Torqus

end
