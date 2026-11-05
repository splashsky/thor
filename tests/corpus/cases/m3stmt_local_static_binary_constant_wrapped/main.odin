package p

f :: proc "contextless" () {
	@(static) x := (((1) + (2)) * (3))
	_ = (x)
}
