package main

import "base:intrinsics"

#assert(intrinsics.has_target_feature("-avx512f"))
#assert(!intrinsics.has_target_feature("-sse2"))
#assert(intrinsics.has_target_feature(""))
#assert(intrinsics.has_target_feature(",,+sse2,,-avx512f,"))
#assert(!intrinsics.has_target_feature("sse2,avx512f"))
#assert(!intrinsics.has_target_feature("neon"))
