package p

f :: proc "contextless" () {
	@(static, rodata) x: ([2]int) = {1, 2}
	(x)[(0)] = (2)
}
