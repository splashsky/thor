package p

f :: proc "contextless" (v: (int)) {
	@(static) x := ((1) if (true) else (v))
	_ = (x)
}

g :: proc "contextless" (v: (int)) {
	@(thread_local) y := ((v) when (true) else (1))
	_ = (y)
}

h :: proc "contextless" () {
	@(static) z := ((true) ? (1) : (2))
	_ = (z)
}
