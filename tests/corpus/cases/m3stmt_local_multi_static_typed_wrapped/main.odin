package p

f :: proc "contextless" () {
	@(static) a, b: (u8) = (1), (2)
	_, _ = (a), (b)
}
