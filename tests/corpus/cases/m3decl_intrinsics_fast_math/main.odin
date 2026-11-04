package p

import "base:intrinsics"

Flag :: intrinsics.Fast_Math_Flag
Flags :: intrinsics.Fast_Math_Flags
#assert(size_of(Flag) == 1)
#assert(size_of(Flags) == 4)
#assert(u8(Flag.Allow_Reassoc) == 0)
#assert(u8(Flag.No_NaNs) == 1)
#assert(u8(Flag.No_Infs) == 2)
#assert(u8(Flag.No_Signed_Zeros) == 3)
#assert(u8(Flag.Allow_Reciprocal) == 4)
#assert(u8(Flag.Allow_Contract) == 5)
#assert(u8(Flag.Approx_Func) == 6)
#assert(.Allow_Contract in Flags{.Allow_Contract})
