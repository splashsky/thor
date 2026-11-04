package main

import intrinsics "base:intrinsics"

when intrinsics.has_target_feature(("sse2,+not-a-target-feature")) {
	#assert(false)
}

when intrinsics.has_target_feature(("-not-a-target-feature")) {
	#assert(true)
}

main :: proc() {}
