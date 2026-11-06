package main

@(enable_target_feature = ("avx2"))
add :: (#force_inline proc "c" (x: (int), $N: (int)) -> (int) {
	return (x + N)
})

@(enable_target_feature = ("avx2"))
use :: proc() {
	_ = (add)((1), (2))
}

main :: proc() {}
