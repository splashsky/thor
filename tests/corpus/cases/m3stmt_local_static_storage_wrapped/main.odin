package p

f :: proc "contextless" () {
	@(static) x := (1)
	(x) += (2)
	_ = (x)
}

g :: proc "contextless" () {
	@(thread_local) y: (int)
	(y) += (1)
	_ = (y)
}
