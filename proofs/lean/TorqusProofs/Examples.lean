/-
Copyright (c) 2026 Ryuhei Morita. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Ryuhei Morita
-/
import TorqusProofs.Schoolbook
import TorqusProofs.Rotate
import TorqusProofs.Gadget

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

end Torqus
