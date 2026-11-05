package p

f :: proc "contextless" () {
	defer {
		@(thread_local) x := (1)
		_ = (x)
	}
}
