package p

f :: proc "contextless" () {
	@(static, rodata) x := (1)
	(x) += (2)
}
