package p

f :: proc "contextless" (v: (int)) {
	defer {
		@(static) x := (v)
		_ = (x)
	}
}
