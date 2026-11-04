package p

import "base:intrinsics"
#assert(intrinsics.Fast_Math_Flags != bit_set[intrinsics.Fast_Math_Flag; u32])
#assert(intrinsics.Fast_Math_Flags == intrinsics.Fast_Math_Flags)
