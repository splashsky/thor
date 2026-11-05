package p

f :: proc "contextless" () {
	@(thread_local = ("invalid")) x: (int)
	_ = (x)
}
