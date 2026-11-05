package p

f :: proc "contextless" (v: (int)) {
	@(static) x, _ := (1), (v)
	_ = (x)
}

g :: proc "contextless" () {
	@(thread_local) y, _ := (1), (2)
	_ = (y)
}
