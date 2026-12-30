/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
import TorqusProofs.Algebra.Schoolbook
import TorqusProofs.Algebra.Rotate
import TorqusProofs.Leveled.Gadget
import TorqusProofs.Leveled.Phase
import TorqusProofs.Leveled.SampleExtract
import TorqusProofs.Leveled.ModSwitch
import TorqusProofs.Leveled.Trgsw
import TorqusProofs.Algebra.PolyMul
import TorqusProofs.Bootstrap.ExternalProduct
import TorqusProofs.Bootstrap.CMux
import TorqusProofs.Bootstrap.BootstrapKey
import TorqusProofs.Bootstrap.BlindRotate
import TorqusProofs.Bootstrap.GateBootstrap
import TorqusProofs.Leveled.KeySwitch
import TorqusProofs.Leveled.PublicKey
import TorqusProofs.Gate.Gates

/-!
# Small cases checked by evaluation

The definitions agree with each other and with hand-computed values for
`N = 4` over `ZMod 1024`, before any theorem about them is proved.
-/

namespace Torqus

def a : Fin 4 → ZMod 1024 := ![1, 2, 3, 4]
def b : Fin 4 → ZMod 1024 := ![5, 6, 7, 8]

-- (1 + 2X + 3X² + 4X³)(5 + 6X + 7X² + 8X³) mod (X⁴ + 1)
example : negacyclicMul a b = ![-56, -36, 2, 60] := by decide

example : schoolbookAddAssign a b 0 = negacyclicMul a b := by decide
example : schoolbookSubAssign a b 0 = -negacyclicMul a b := by decide

-- X · a = -4 + X + 2X² + 3X³; X⁵ · a = -(X · a); X⁸ · a = a
example : rotate a 1 = ![-4, 1, 2, 3] := by decide
example : rotate a 5 = ![4, -1, -2, -3] := by decide
example : rotate a 8 = a := by decide

-- Digits that the C++ `balanced::gadget_digit` returns for Bg = 32, l = 4
-- and for K = 8, t = 4, on a 32-bit Torus in a 32-bit or a 64-bit word.
example : (List.range 4).map (gadgetDigit 32 32 32 4 0x12345678) = [2, 9, -6, 5] := by decide
example : (List.range 4).map (gadgetDigit 64 32 32 4 0x12345678) = [2, 9, -6, 5] := by decide
example : (List.range 4).map (gadgetDigit 32 32 32 4 0xFFFFFFFF) = [0, 0, 0, 0] := by decide
example : (List.range 4).map (gadgetDigit 32 32 32 4 0x80000000) = [-16, 0, 0, 0] := by decide
example : (List.range 4).map (keySwitchDigit 32 32 8 4 0x12345678) = [1, -3, -4, 3] := by
  decide
example : (List.range 4).map (keySwitchDigit 32 32 8 4 0x80000000) = [-4, 0, 0, 0] := by
  decide

-- Values that the C++ `tlwe::decrypt`, `trlwe::decrypt`, `leveled::Add`,
-- `leveled::Sub` and `rotate` return for `ModTorus<10>`, n = 3 and N = 4.
def c₁ : Tlwe (ZMod 1024) 3 := ⟨![1000, 3, 517], 7⟩
def c₂ : Tlwe (ZMod 1024) 3 := ⟨![20, 900, 33], 1000⟩
def s₃ : Fin 3 → ZMod 1024 := ![1, 0, 1]

example : tlweDecrypt s₃ c₁ = 538 := by decide
example : tlweDecrypt s₃ c₂ = 947 := by decide
example : (tlweAdd c₁ c₂).a = ![1020, 903, 550] ∧ (tlweAdd c₁ c₂).b = 1007 := by decide
example : (tlweSub c₁ c₂).a = ![980, 127, 484] ∧ (tlweSub c₁ c₂).b = 31 := by decide

-- Public-key encryption of 5 with the samples `c₁` and `c₂`, choosing both
-- and then only `c₂`.
example : (tlwePublicEncrypt ![c₁, c₂] ![1, 1] 5).a = ![1020, 903, 550] ∧
    (tlwePublicEncrypt ![c₁, c₂] ![1, 1] 5).b = 1012 := by decide
example : (tlwePublicEncrypt ![c₁, c₂] ![0, 1] 5).a = ![20, 900, 33] ∧
    (tlwePublicEncrypt ![c₁, c₂] ![0, 1] 5).b = 1005 := by decide
example : tlweDecrypt s₃ (tlwePublicEncrypt ![c₁, c₂] ![1, 1] 5) = 466 := by decide

def r : Trlwe (ZMod 1024) 4 := ⟨a, b⟩
def s₄ : Fin 4 → ZMod 1024 := ![1, 0, 1, 1]

example : trlweDecrypt s₄ r = ![9, 11, 7, 1] := by decide
example : (trlweRotate r 5).a = ![4, 1023, 1022, 1021] ∧
    (trlweRotate r 5).b = ![8, 1019, 1018, 1017] := by decide
example : trlweDecrypt s₄ (trlweRotate r 5) = ![1, 1015, 1013, 1017] := by decide

-- Values that the C++ `SampleExtract` returns for `r`, and `trlwe::decrypt` for
-- them: coefficient `p` of `trlweDecrypt s₄ r` above.
example : (sampleExtract r 0).a = ![1, 1020, 1021, 1022] ∧ (sampleExtract r 0).b = 5 := by
  decide
example : (sampleExtract r 2).a = ![3, 2, 1, 1020] ∧ (sampleExtract r 2).b = 7 := by
  decide
example : (sampleExtract r 3).a = ![4, 3, 2, 1] ∧ (sampleExtract r 3).b = 8 := by
  decide
example : tlweDecrypt s₄ (sampleExtract r 0) = 9 := by decide
example : tlweDecrypt s₄ (sampleExtract r 2) = 7 := by decide
example : tlweDecrypt s₄ (sampleExtract r 3) = 1 := by decide

-- Values that the C++ `mod_switch` returns: from `ModTorus<32>`, `ModTorus<64>`,
-- `ModTorus<16>` and `ModTorus<10>` to `ModInt<M>`, and between `ModTorus`es.
-- `0xFFFFFFFFFFFFFFFF` overflows `raw + half`; `0xFFFFF` and `0x100000` sit on
-- either side of half a step.
example : modSwitchTorus 32 32 2048 0 = 0 := by decide
example : modSwitchTorus 32 32 2048 0x80000000 = 1024 := by decide
example : modSwitchTorus 32 32 2048 0xFFFFFFFF = 0 := by decide
example : modSwitchTorus 32 32 2048 0x12345678 = 146 := by decide
example : modSwitchTorus 32 32 2048 0xFFFFF = 0 := by decide
example : modSwitchTorus 32 32 2048 0x100000 = 1 := by decide
example : modSwitchTorus 64 64 2048 0xFFFFFFFFFFFFFFFF = 0 := by decide
example : modSwitchTorus 64 64 2048 0x8000000000000000 = 1024 := by decide
example : modSwitchTorus 64 64 2048 0x123456789ABCDEF0 = 146 := by decide
example : modSwitchTorus 32 16 64 0xABCD = 43 := by decide
example : modSwitchTorus 32 16 64 0xFFFF = 0 := by decide
example : modSwitchTorus 32 10 2048 1000 = 2000 := by decide
example : modSwitchTorusTorus 32 32 64 0xFFFFFFFFFFFFFFFF = 0 := by decide
example : modSwitchTorusTorus 32 32 64 0x123456789ABCDEF0 = 305419897 := by decide
example : modSwitchTorusTorus 32 32 16 0xABCD = 2882338816 := by decide
example : modSwitchTorusTorus 32 16 32 0x12348000 = 4661 := by decide
example : modSwitchTorusTorus 32 16 32 0x12347FFF = 4660 := by decide

-- Values that the C++ `gadget::entry` returns. `ModTorus<32>` with `Bbit = 8`
-- and `ModTorus<64>` with `Bbit = 16` reach `Bbit * (j + 1) = qbit` at `j = 3`.
example : gadgetEntry 32 32 32 8 3 = 1 := by decide
example : gadgetEntry 32 32 32 8 0 = 16777216 := by decide
example : gadgetEntry 64 64 64 16 3 = 1 := by decide
example : gadgetEntry 64 64 64 16 0 = 281474976710656 := by decide
example : gadgetEntry 32 32 16 2 1 = 4096 := by decide
example : gadgetEntry 32 32 10 2 0 = 256 := by decide

-- Rows that the C++ `trgsw::encrypt` returns for `ModTorus<16>`, `N = 4`,
-- `B = 4`, `l = 3`, `pt[0] = 3`, no noise, the secret `s₄`, and the `a()`s
-- `randomize` filled, replayed from the same engine.
def trgswA : Fin 6 → Fin 4 → ZMod (2 ^ 16) :=
  ![![61615, 58564, 49689, 10742], ![34140, 60601, 56718, 2583],
    ![27354, 45960, 19623, 38886], ![38467, 53459, 919, 13927],
    ![28232, 53593, 61806, 64042], ![1092, 50608, 55167, 57735]]
def trgswS : Fin 4 → ZMod (2 ^ 16) := ![1, 0, 1, 1]
def trgswCt : Trgsw (ZMod (2 ^ 16)) 4 3 := trgswEncrypt 32 32 16 2 trgswS trgswA 0 3

example : (trgswCt 0).a = ![45231, 58564, 49689, 10742] ∧
    (trgswCt 0).b = ![18898, 63669, 35026, 65385] := by decide
example : (trgswCt 1).a = ![46428, 60601, 56718, 2583] ∧
    (trgswCt 1).b = ![47893, 1300, 22739, 31788] := by decide
example : (trgswCt 2).a = ![30426, 45960, 19623, 38886] ∧
    (trgswCt 2).b = ![27307, 52987, 8091, 46664] := by decide
example : (trgswCt 3).a = ![38467, 53459, 919, 13927] ∧
    (trgswCt 3).b = ![33241, 38613, 25459, 40317] := by decide
example : (trgswCt 4).a = ![28232, 53593, 61806, 64042] ∧
    (trgswCt 4).b = ![56193, 58817, 25996, 14795] := by decide
example : (trgswCt 5).a = ![1092, 50608, 55167, 57735] ∧
    (trgswCt 5).b = ![29461, 3242, 64060, 43899] := by decide

-- Values that the C++ `ExternalProduct::exec_impl<SchoolbookPolyMul>` returns for
-- `trgswCt` and the TRLWE `extC`, and `trlwe::decrypt` for them under `trgswS`.
def extC : Trlwe (ZMod (2 ^ 16)) 4 := ⟨![1000, 40000, 12345, 65535], ![7, 30000, 50000, 32768]⟩
def extOut : Trlwe (ZMod (2 ^ 16)) 4 :=
  externalProduct 16 (schoolbookPolyMul _ 4) 32 4 3 trgswCt extC

set_option maxRecDepth 100000 in
example : extOut.a = ![48008, 50924, 956, 27983] ∧ extOut.b = ![18656, 28129, 501, 36803] := by
  decide
example : trlweDecrypt trgswS extC = ![51352, 2344, 36654, 57305] := by decide
set_option maxRecDepth 100000 in
example : trlweDecrypt trgswS extOut = ![22528, 6144, 45056, 40960] := by decide

-- The error of `extOut`: its decryption minus `μ = 3` times that of `extC`, at
-- most `2 * l * N * (B / 2) * β + μ * (1 + N) * (2^(q - b * l) / 2) = 3 * 5 * 512`
-- with no noise (`β = 0`), as `trlwePhase_externalProduct_bound` says. The errors
-- are -456, -888, 630 and 117. Like every value here, they are in units of
-- `2^-16`, the step of `ModTorus<16>`: on the torus, about -0.0070, -0.0135,
-- 0.0096 and 0.0018, against a bound of 7680 / 2^16, about 0.117.
set_option maxRecDepth 100000 in
example : ∀ j, |(trlweDecrypt trgswS extOut j - 3 * trlweDecrypt trgswS extC j).valMinAbs| ≤
    3 * (1 + 4) * 512 := by
  decide
set_option maxRecDepth 100000 in
example : (fun j => (trlweDecrypt trgswS extOut j - 3 * trlweDecrypt trgswS extC j).valMinAbs) =
    ![-456, -888, 630, 117] := by
  decide

-- With no noise the error is all rounding: `μ = 3` times `extProdRound`, as
-- `trlwePhase_externalProduct_err` says.
set_option maxRecDepth 100000 in
example : (fun j => 3 * extProdRound 32 16 4 2 3 ![1, 0, 1, 1] extC j) =
    ![-456, -888, 630, 117] := by
  decide

-- `CMux::exec_impl` for `ModTorus<16>`, `N = 4`, `B = 4`, `l = 3`, with the
-- TRGSWs of `μ = 0` and `μ = 1` that `trgsw::encrypt` returns for the rows of
-- `trgswA` (the same engine, seed 7), `cand0 = extC` and `cand1 = cmuxC1`, and
-- `trlwe::decrypt` for them under `trgswS`.
def cmuxBk (μ : ℕ) : Trgsw (ZMod (2 ^ 16)) 4 3 := trgswEncrypt 32 32 16 2 trgswS trgswA 0 μ
def cmuxC1 : Trlwe (ZMod (2 ^ 16)) 4 :=
  ⟨![20000, 3, 65000, 777], ![16384, 49152, 100, 60000]⟩
def cmuxOut (μ : ℕ) : Trlwe (ZMod (2 ^ 16)) 4 :=
  cmux 16 (schoolbookPolyMul _ 4) 32 4 3 (cmuxBk μ) extC cmuxC1

example : (cmuxBk 0 0).a = ![61615, 58564, 49689, 10742] ∧
    (cmuxBk 0 3).b = ![49625, 38613, 25459, 40317] := by decide
example : (cmuxBk 1 0).a = ![12463, 58564, 49689, 10742] ∧
    (cmuxBk 1 3).b = ![473, 38613, 25459, 40317] := by decide
example : trlweDecrypt trgswS cmuxC1 = ![61387, 49390, 46949, 39220] := by decide
set_option maxRecDepth 100000 in
example : (cmuxOut 0).a = ![45255, 61548, 57413, 10436] ∧
    (cmuxOut 0).b = ![43182, 61579, 63350, 43472] := by
  decide
set_option maxRecDepth 100000 in
example : (cmuxOut 1).a = ![64711, 21612, 44101, 11460] ∧
    (cmuxOut 1).b = ![59566, 15499, 13174, 5584] := by
  decide

-- With `μ = 0` and no noise, the error bound of `trlwePhase_cmux` is `0`: the
-- output decrypts to exactly what `extC` does.
set_option maxRecDepth 100000 in
example : trlweDecrypt trgswS (cmuxOut 0) = trlweDecrypt trgswS extC := by decide

-- With `μ = 1`, the output decrypts to what `cmuxC1` does, up to errors of -819,
-- 58, -55 and -347 in units of `2^-16` (about -0.0125, 0.0009, -0.0008 and
-- -0.0053 on the torus), at most `1 * (1 + 4) * 512 = 2560` (about 0.039).
set_option maxRecDepth 100000 in
example : (fun j => (trlweDecrypt trgswS (cmuxOut 1) j - trlweDecrypt trgswS cmuxC1 j).valMinAbs) =
    ![-819, 58, -55, -347] := by
  decide

-- `bootstrap_key::generate` for `ModTorus<16>`, `N = 4`, `B = 4`, `l = 3`, LWE
-- secret `![0, 1]` and TRLWE secret `trgswS`, with `bkA` the rows' `a()` that
-- `randomize` drew from `std::mt19937` seeded with 11, and no noise.
def bkA : Fin 2 → Fin 6 → Fin 4 → ZMod (2 ^ 16) :=
  ![![![10137, 36543, 21584, 7259], ![30369, 49735, 62290, 20248], ![15776, 36653, 46316, 60029],
      ![32081, 36791, 17677, 57676], ![39533, 38492, 25264, 40701], ![62340, 6690, 8332, 65409]],
    ![![59210, 15397, 30197, 17639], ![27128, 37521, 32323, 34118], ![31869, 60495, 32352, 35863],
      ![7636, 19537, 42075, 41368], ![29355, 50546, 61682, 11968], ![20379, 23366, 52313, 62827]]]
def bk : Fin 2 → Trgsw (ZMod (2 ^ 16)) 4 3 :=
  bootstrapKeyGenerate 32 32 16 2 trgswS bkA 0 ![0, 1]

example : (bk 0 0).a = ![10137, 36543, 21584, 7259] ∧
    (bk 0 0).b = ![17546, 7700, 24462, 53939] := by decide
example : (bk 0 3).a = ![32081, 36791, 17677, 57676] ∧
    (bk 0 3).b = ![43149, 26974, 57618, 61012] := by decide
example : (bk 1 0).a = ![10058, 15397, 30197, 17639] ∧
    (bk 1 0).b = ![13616, 33097, 6232, 26710] := by decide
example : (bk 1 2).a = ![32893, 60495, 32352, 35863] ∧
    (bk 1 2).b = ![4558, 57816, 28358, 62691] := by decide
example : (bk 1 3).a = ![7636, 19537, 42075, 41368] ∧
    (bk 1 3).b = ![27944, 1630, 8343, 3005] := by decide
example : (bk 1 5).a = ![20379, 23366, 52313, 62827] ∧
    (bk 1 5).b = ![11260, 39298, 9865, 41036] := by decide

-- Rows 2 and 5 of TRGSW 1, whose bit is 1, decrypt to `-(1 / 4^3) * s` and
-- `1 / 4^3`, `1024` in units of `2^-16`.
example : trlweDecrypt trgswS (bk 1 2) = ![64512, 0, 64512, 64512] := by decide
example : trlweDecrypt trgswS (bk 1 5) = ![1024, 0, 0, 0] := by decide

-- `BlindRotate::exec_impl` with `ExternalProduct<SchoolbookPolyMul>` for the test
-- vector `extC`, `amount` `![3, 5, 6]` in `ModInt<8>` and the key `bk` above, whose
-- LWE secret is `![0, 1]`: `trlwePhase_blindRotate` gives the power
-- `X^((8 - 6) % 8 + 3 * 0 + 5 * 1) = X^7`.
def brOut : Trlwe (ZMod (2 ^ 16)) 4 :=
  blindRotate 16 (schoolbookPolyMul _ 4) 32 4 3 extC ![3, 5, 6] bk

set_option maxRecDepth 100000 in
example : brOut.a = ![33575, 26330, 12222, 8707] ∧ brOut.b = ![62817, 41280, 29050, 16684] := by
  decide

-- Its decryption minus that of `X^7 * extC`: errors of -86, -775, 191 and -576 in
-- units of `2^-16`, at most `n * 2 * l * N * (B / 2) * β = 0` with no noise plus
-- `(0 + 1) * (1 + 4) * 512 = 2560` for the rounding.
set_option maxRecDepth 100000 in
example : (fun j => (trlweDecrypt trgswS brOut j -
    trlweDecrypt trgswS (trlweRotate extC 7) j).valMinAbs) = ![-86, -775, 191, -576] := by
  decide

-- `GateBootstrap::exec_impl` with `ExternalProduct<SchoolbookPolyMul>`,
-- `mu = 16384` (`1 / 4`) and the test vector `testvector::generate(mu / 2)` that the
-- gates pass, for the key `bk` above and inputs `TLWE<ModTorus<16>, 2>` with
-- `a() = ![1234, 20000]`. Under the LWE secret `![0, 1]`, `gbIn 36884` has phase
-- `16884`, about `0.258`, and `gbIn 20300` has phase `300`, about `0.005`.
def gbIn (b : ZMod (2 ^ 16)) : Tlwe (ZMod (2 ^ 16)) 2 := ⟨![1234, 20000], b⟩
def gbOut (b : ZMod (2 ^ 16)) : Tlwe (ZMod (2 ^ 16)) 4 :=
  gateBootstrap 16 (schoolbookPolyMul _ 4) 32 4 3 32 16 16384 ⟨0, testVector 8192⟩ (gbIn b) bk

set_option maxRecDepth 100000 in
example : (gbOut 36884).a = ![47629, 3924, 38363, 33732] ∧ (gbOut 36884).b = 5036 := by
  decide
set_option maxRecDepth 100000 in
example : (gbOut 20300).a = ![33732, 17907, 61612, 27173] ∧ (gbOut 20300).b = 56981 := by
  decide

-- Rounded to multiples of `1 / 8`, the phases are `3 / 8`, in `[1/4, 3/4)`, and `0`:
-- the outputs decrypt under `trgswS` to `mu / 2 + mu / 2 = 16384` and
-- `mu / 2 - mu / 2 = 0`, here with no error.
set_option maxRecDepth 100000 in
example : tlweDecrypt trgswS (gbOut 36884) = 16384 := by decide
set_option maxRecDepth 100000 in
example : tlweDecrypt trgswS (gbOut 20300) = 0 := by decide

-- `key_switch_key::generate<SrcLwe, DstLwe, kst_params<4, 3>>` from a
-- `TLWE<ModTorus<32>, 3>` with secret `![1, 0, 1]` to a `TLWE<ModTorus<16>, 2>` with
-- secret `![1, 1]`, with no noise and `std::mt19937(7)`: `ksA i j` is the `a()` that
-- `randomize` gave entry `[i][j]`.
def ksA : Fin 3 → Fin 3 → Fin 2 → ZMod (2 ^ 16) :=
  ![![![61615, 58564], ![49689, 10742], ![38467, 53459]],
    ![![919, 13927], ![34140, 60601], ![56718, 2583]],
    ![![28232, 53593], ![61806, 64042], ![27354, 45960]]]
def ksk : Fin 3 → Fin 3 → Tlwe (ZMod (2 ^ 16)) 2 :=
  keySwitchKeyGenerate 32 32 16 4 3 ![1, 1] ksA (fun _ _ => 0) ![1, 0, 1]

example : (fun i j => (ksk i j).b) =
    ![![5491, 64527, 27414], ![14846, 29205, 59301], ![32673, 64408, 8802]] := by
  decide

-- `KeySwitch::exec_impl` on `ksIn`, whose phase under `![1, 0, 1]` is
-- `2^30 + 12345`, about `0.250003`. `mod_switch` narrows it to `2^-16` steps.
def ksIn : Tlwe (ZMod (2 ^ 32)) 3 :=
  ⟨![123456789, 3000000000, 987654321], 2184865279⟩
def ksOut : Tlwe (ZMod (2 ^ 16)) 2 := keySwitch 32 16 32 4 3 ksIn ksk

example : tlwePhase (fun i => ((![1, 0, 1] : Fin 3 → ℕ) i : ZMod (2 ^ 32))) ksIn =
    2 ^ 30 + 12345 := by
  decide
example : ksOut.a = ![4708, 29416] ∧ ksOut.b = 50054 := by decide

-- The output decrypts to `15930`, `16384 - 454` (2^-16 units). In
-- `tlwePhase_keySwitch_round`, `x = 16384` is the phase rounded to `2^-16` steps, and
-- with no noise the error `-454`, about `-0.007`, comes from the digits; its bound is
-- `(∑ i, z i) * 2^(16 - 2 * 3) / 2 = 1024`, about `0.016`.
example : tlweDecrypt ![1, 1] ksOut = 15930 := by decide

-- Written out (`tlwePhase_keySwitch_err` and `keySwitch_modRound`): the error `-454`
-- is `keySwitchRound`, and `mod_switch` rounds the phase `2^30 + 12345` to
-- `16384 * 2^16 = 2^30` by `keySwitchModRound = -12345` (2^-32 units).
example : keySwitchRound 32 16 32 4 2 3 ksIn ![1, 0, 1] = -454 := by decide
example : keySwitchModRound 32 16 32 ksIn ![1, 0, 1] = -12345 := by decide

-- `key_switch_key::generate<ExtractedLwe<Rlwe>, Lwe, kst_params<4, 3>>` for the
-- gates: from the bootstrap's output, a `TLWE<ModTorus<16>, 4>` under `trgswS`, back to
-- the LWE secret `![0, 1]` of `bk`, with no noise and `std::mt19937(5)`.
def gateKsA : Fin 4 → Fin 3 → Fin 2 → ZMod (2 ^ 16) :=
  ![![![35683, 18638], ![20463, 59069], ![35814, 56438]],
    ![![5520, 59465], ![33800, 33508], ![16103, 34750]],
    ![![35227, 51824], ![2718, 20176], ![7687, 28876]],
    ![![32655, 35953], ![30133, 61415], ![27728, 63515]]]
def gateKsk : Fin 4 → Fin 3 → Tlwe (ZMod (2 ^ 16)) 2 :=
  keySwitchKeyGenerate 32 32 16 4 3 ![0, 1] gateKsA (fun _ _ => 0) ![1, 0, 1, 1]

example : (fun i j => (gateKsk i j).b) =
    ![![35022, 63165, 57462], ![59465, 33508, 34750], ![2672, 24272, 29900],
      ![52337, 65511, 64539]] := by
  decide

-- Inputs: bit `x` as `x / 4` under `![0, 1]`, plus an error of `300` for the first
-- input and `-500` for the second (2^-16 units).
def gateIn1 (x : Bool) : Tlwe (ZMod (2 ^ 16)) 2 := ⟨![1234, 20000], if x then 36684 else 20300⟩
def gateIn2 (x : Bool) : Tlwe (ZMod (2 ^ 16)) 2 := ⟨![777, 40000], if x then 55884 else 39500⟩

example : tlwePhase (fun i => ((![0, 1] : Fin 2 → ℕ) i : ZMod (2 ^ 16))) (gateIn1 true) =
    16384 + 300 := by
  decide

def gateAnd (x1 x2 : Bool) : Tlwe (ZMod (2 ^ 16)) 2 :=
  homAnd 16 (schoolbookPolyMul _ 4) 32 4 3 4 3 (gateIn1 x1) (gateIn2 x2) bk gateKsk
def gateOr (x1 x2 : Bool) : Tlwe (ZMod (2 ^ 16)) 2 :=
  homOr 16 (schoolbookPolyMul _ 4) 32 4 3 4 3 (gateIn1 x1) (gateIn2 x2) bk gateKsk
def gateAndNot (x1 x2 : Bool) : Tlwe (ZMod (2 ^ 16)) 2 :=
  homAndNot 16 (schoolbookPolyMul _ 4) 32 4 3 4 3 (gateIn1 x1) (gateIn2 x2) bk gateKsk
def gateXor (x1 x2 : Bool) : Tlwe (ZMod (2 ^ 16)) 2 :=
  homXor 16 (schoolbookPolyMul _ 4) 32 4 3 4 3 (gateIn1 x1) (gateIn2 x2) bk gateKsk

-- The outputs, from running the gates' `exec_impl` and `key_switch` in C++.
set_option maxRecDepth 100000 in
example :
    (gateAnd false false).a = ![46613, 44371] ∧ (gateAnd false false).b = 44789 ∧
    (gateAnd false true).a = ![7687, 19797] ∧ (gateAnd false true).b = 18840 ∧
    (gateAnd true false).a = ![7687, 19797] ∧ (gateAnd true false).b = 18840 ∧
    (gateAnd true true).a = ![24901, 30067] ∧ (gateAnd true true).b = 46033 := by
  decide
set_option maxRecDepth 100000 in
example :
    (gateOr false false).a = ![7687, 19797] ∧ (gateOr false false).b = 18840 ∧
    (gateOr false true).a = ![24901, 30067] ∧ (gateOr false true).b = 46033 ∧
    (gateOr true false).a = ![24901, 30067] ∧ (gateOr true false).b = 46033 ∧
    (gateOr true true).a = ![27635, 8095] ∧ (gateOr true true).b = 25436 := by
  decide
set_option maxRecDepth 100000 in
example :
    (gateAndNot false false).a = ![4256, 39019] ∧ (gateAndNot false false).b = 38935 ∧
    (gateAndNot false true).a = ![62781, 52200] ∧ (gateAndNot false true).b = 53346 ∧
    (gateAndNot true false).a = ![36495, 63604] ∧ (gateAndNot true false).b = 13306 ∧
    (gateAndNot true true).a = ![4256, 39019] ∧ (gateAndNot true true).b = 38935 := by
  decide
set_option maxRecDepth 100000 in
example :
    (gateXor false false).a = ![65385, 47118] ∧ (gateXor false false).b = 46967 ∧
    (gateXor false true).a = ![55514, 37647] ∧ (gateXor false true).b = 54182 ∧
    (gateXor true false).a = ![55514, 37647] ∧ (gateXor true false).b = 54182 ∧
    (gateXor true true).a = ![65385, 47118] ∧ (gateXor true true).b = 46967 := by
  decide

-- Under `![0, 1]` the outputs decrypt to the gate's bit `/ 4` plus errors from
-- `-1146` to `1146` (2^-16 units), e.g. `HomAndNot(false, true)` to `1146` and
-- `HomAnd(true, true)` to `16384 - 418`. `gateErr` is `0` from the keys' noise plus
-- `1 * (1 + 4) * 512 = 2560` and `3 * 512 = 1536` from rounding, `4096`, below
-- `2^16 / 8`, so `dialIndex_tlweDecrypt` applies. The gate theorems' hypothesis on
-- the inputs does not hold here: with `N = 4` the rounding to multiples of `1 / 8`
-- alone can reach the margin `1 / 8`.
example : gateErr 2 4 3 4 2 16 0 4 2 3 0 ![1, 0, 1, 1] ![0, 1] = 4096 := by decide
set_option maxRecDepth 100000 in
example : tlweDecrypt ![0, 1] (gateAndNot false true) = 1146 ∧
    tlweDecrypt ![0, 1] (gateAnd true true) = 16384 - 418 := by
  decide

-- With no noise in the keys, these errors are `gateTailErr`, as
-- `tlwePhase_homAndNot_err` and `tlwePhase_homAnd_err` say.
set_option maxRecDepth 100000 in
example : gateTailErr 16 (schoolbookPolyMul _ 4) 32 4 2 3 4 2 3 ![1, 0, 1, 1] ![0, 1]
      (tlweAdd ⟨0, torusOf 16 1 8⟩ (tlweSub (gateIn1 false) (gateIn2 true))) bk
      (fun _ _ _ => 0) (fun _ _ => 0) = 1146 ∧
    gateTailErr 16 (schoolbookPolyMul _ 4) 32 4 2 3 4 2 3 ![1, 0, 1, 1] ![0, 1]
      (tlweAdd ⟨0, -torusOf 16 1 8⟩ (tlweAdd (gateIn1 true) (gateIn2 true))) bk
      (fun _ _ _ => 0) (fun _ _ => 0) = -418 := by
  decide
set_option maxRecDepth 100000 in
example : ∀ x1 x2, dialIndex 4 16 (tlweDecrypt ![0, 1] (gateAnd x1 x2)).val = (x1 && x2).toNat ∧
    dialIndex 4 16 (tlweDecrypt ![0, 1] (gateOr x1 x2)).val = (x1 || x2).toNat ∧
    dialIndex 4 16 (tlweDecrypt ![0, 1] (gateAndNot x1 x2)).val = (x1 && !x2).toNat ∧
    dialIndex 4 16 (tlweDecrypt ![0, 1] (gateXor x1 x2)).val = (x1 ^^ x2).toNat := by
  decide

end Torqus
