package p

f :: proc "contextless" (v: (int)) {
	@(static, thread_local) x := (v)
	_ = (x)
}
