package main

import "base:intrinsics"

#assert(intrinsics.has_target_feature("sse2"))
#assert(!intrinsics.has_target_feature("avx"))
#assert(intrinsics.has_target_feature("+sse2,-avx"))
#assert(intrinsics.has_target_feature(""))

main :: proc() {}
