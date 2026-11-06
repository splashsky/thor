package main

@(enable_target_feature = ("avx2"))
work :: (#force_inline proc "contextless" () {})

main :: proc() {
	(work)()
}
