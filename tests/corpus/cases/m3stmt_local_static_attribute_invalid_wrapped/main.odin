package p

f :: proc "contextless" () {
	@(static = (true)) x := (1)
	_ = (x)
}
