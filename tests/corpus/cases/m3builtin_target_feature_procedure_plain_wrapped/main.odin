package main

import "base:intrinsics"

work :: (proc "contextless" () {})

main :: proc() {
	_ = (intrinsics.has_target_feature)((work))
}
