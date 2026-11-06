package main

import "base:intrinsics"

@(require_target_feature = ("-avx2"))
work :: (proc "contextless" () {})

main :: proc() {
	#assert(!(intrinsics.has_target_feature)(("avx2")))
	#assert((intrinsics.has_target_feature)(("avx")))
	(work)()
}
