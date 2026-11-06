package main

@(enable_target_feature = ("avx2"))
add :: (proc "c" (x: (int), $N: (int)) -> (int) {
	return (x + N)
})

main :: proc() {
	_ = #force_inline (add)((1), (2))
}
