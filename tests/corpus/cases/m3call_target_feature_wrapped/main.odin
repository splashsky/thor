package main

@(enable_target_feature = ("avx2"))
work :: (#force_inline proc "contextless" () {})

@(enable_target_feature = ("avx2,bmi"))
same :: proc "contextless" () {
	(work)()
}

main :: proc() {
	#force_no_inline (work)()
}
