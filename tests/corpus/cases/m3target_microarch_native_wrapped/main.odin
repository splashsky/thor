package main

import "base:intrinsics"

@(enable_target_feature = ("avx2"))
work :: (proc "contextless" () {})

main :: proc() {
	#assert((intrinsics.has_target_feature)((work)) == (intrinsics.has_target_feature)(("avx2")))
}
