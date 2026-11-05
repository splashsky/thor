package p

f :: proc "contextless" () {
	@(static) a, b := (1), (2)
	@(thread_local) c, d: (int)
	(a), (c) = (b), (d)
	_, _ = (a), (c)
}
