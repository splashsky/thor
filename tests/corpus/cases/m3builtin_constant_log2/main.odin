package main
import intrinsics "base:intrinsics"
#assert(intrinsics.constant_log2(0) == -1)
#assert(intrinsics.constant_log2(1) == 0)
#assert(intrinsics.constant_log2(-8) == 3)
#assert(intrinsics.constant_log2(1 << 200) == 200)
main :: proc() {}
