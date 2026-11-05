package p

f :: proc "contextless" (v: (int)) {
	@(static) a, b := (1), (v)
	_, _ = (a), (b)
}
