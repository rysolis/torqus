/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
module

public import TorqusProofs.Leveled.KeySwitch

/-!
# Public-key encryption

`Encryptor<PublicKey<TLWE<Torus, n>, PkSamples>>::encrypt`: each sample of the
public key times its `0` or `1`, summed, with the message added to `b()`. The
phase is the message plus the chosen samples' phases.
-/

@[expose] public section

namespace Torqus

variable {R : Type*} [CommRing R] {n : ℕ}

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: model of the C++ code

Compare the definition with `include/torqus/encryptor.hpp`.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- `Encryptor<PublicKey<TLWE<Torus, n>, K>, Engine>::encrypt(message)`: `pk i`
is `key[i]` (`sample`), `pick i` is `pick`, what `bit(eng_.get())` returned
for it, and `m` is `message`. A default `TLWE` has every coefficient 0. Pass
`i` adds `pick` times each coefficient of `sample`, `b()` included, to `ct`'s,
which is `tlweAdd ct (tlweScale (pick i) (pk i))`.

```cpp
std::uniform_int_distribution<uint32_t> bit(0, 1);
const key_type& key = *key_;
TLWE<Torus, n> ct;
for (uint32_t i = 0; i < PkSamples; ++i) {
  const auto pick = static_cast<uint_for_t<Torus>>(bit(eng_.get()));
  const TLWE<Torus, n>& sample = key[i];
  for (uint32_t j = 0; j < n; ++j) {
    ct.a()[j] = static_cast<Torus>(ct.a()[j]) + pick * sample.a()[j];
  }
  ct.b() += pick * sample.b();
}
ct.b() += message;
``` -/
def tlwePublicEncrypt {K : ℕ} (pk : Fin K → Tlwe R n) (pick : Fin K → ℕ) (m : R) :
    Tlwe R n :=
  let ct := (List.finRange K).foldl
    (fun ct i => tlweAdd ct (tlweScale (pick i : R) (pk i))) ⟨0, 0⟩
  ⟨ct.a, ct.b + m⟩

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## NOT FOR REVIEW: proof steps

Definitions and lemmas the proofs use. No result's statement mentions
them, so they need not be read; Lean checks them.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

private theorem tlwePhase_foldl_scale (s : Fin n → R) {K : ℕ} (pk : Fin K → Tlwe R n)
    (pick : Fin K → ℕ) (xs : List (Fin K)) (ct : Tlwe R n) :
    tlwePhase s (xs.foldl (fun ct i => tlweAdd ct (tlweScale (pick i : R) (pk i))) ct) =
      tlwePhase s ct + (xs.map fun i => (pick i : R) * tlwePhase s (pk i)).sum := by
  induction xs generalizing ct with
  | nil => simp
  | cons i xs ih =>
    rw [List.foldl_cons, ih, List.map_cons, List.sum_cons, tlwePhase_add, tlwePhase_tlweScale]
    ring

/-! ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
## REVIEW: results

Read each statement up to `:= by`. The proof after it is checked by Lean
and need not be read.
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ -/

/-- Under the secret `s`, `tlwePublicEncrypt` of `m` has phase `m` plus each
sample's phase times its `pick`. -/
theorem tlwePhase_tlwePublicEncrypt (s : Fin n → R) {K : ℕ} (pk : Fin K → Tlwe R n)
    (pick : Fin K → ℕ) (m : R) :
    tlwePhase s (tlwePublicEncrypt pk pick m) = m + ∑ i, (pick i : R) * tlwePhase s (pk i) := by
  have h := tlwePhase_foldl_scale s pk pick (List.finRange K) ⟨0, 0⟩
  rw [← Fin.sum_univ_def] at h
  simp only [tlwePhase] at h ⊢
  simp only [tlwePublicEncrypt]
  simp only [Pi.zero_apply, mul_zero, Finset.sum_const_zero, sub_zero, zero_add] at h
  linear_combination h

end Torqus

end
