package p

f :: proc "contextless" (v: (int)) {
	@(static) x := (((v) + (1)) * (2))
	_ = (x)
}

g :: proc "contextless" (v: (bool)) {
	@(thread_local) y := ((false) && (v))
	_ = (y)
}
