package p

f :: proc "contextless" (v: (int)) {
	@(static) x := (v)
	_ = (x)
}
