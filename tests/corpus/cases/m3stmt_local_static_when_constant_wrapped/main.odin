package p

f :: proc "contextless" (v: (int)) {
	@(static) x := ((1) when (true) else (v))
	_ = (x)
}
