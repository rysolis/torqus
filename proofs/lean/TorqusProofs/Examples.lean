/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
import TorqusProofs.Schoolbook
import TorqusProofs.Rotate
import TorqusProofs.Gadget
import TorqusProofs.Phase
import TorqusProofs.SampleExtract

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

end Torqus
