package p

f :: proc "contextless" () {
	defer {
		@(static) x := (1)
		_ = (x)
	}
}
