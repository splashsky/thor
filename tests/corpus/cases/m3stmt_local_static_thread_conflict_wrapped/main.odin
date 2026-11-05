package p

f :: proc "contextless" () {
	@(static, thread_local) x: (int)
	_ = (x)
}
