package p

f :: proc "contextless" () {
	@(static) x := (-(1))
	@(thread_local) y := (cast((u32))(1))
	_, _ = (x), (y)
}
