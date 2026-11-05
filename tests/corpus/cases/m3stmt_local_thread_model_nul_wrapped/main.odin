package p

f :: proc "contextless" () {
	@(thread_local = ("bad\x00tail")) x: (int)
	_ = (x)
}
