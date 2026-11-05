package p

f :: proc "contextless" () {
	@(static, rodata) a, b := (1), (2)
	(a), (b) = (3), (4)
}
