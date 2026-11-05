package p

f :: proc "contextless" () {
	@(rodata) x := (1)
	_ = (x)
}
