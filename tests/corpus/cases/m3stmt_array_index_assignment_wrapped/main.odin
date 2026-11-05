package p

f :: proc "contextless" (i: int) -> int {
	a: [4]int
	((a)[(i)]) = (3)
	return (a)[(i)]
}

g :: proc "contextless" (s: []int, i: int) {
	((s)[(i)]) = (1)
}
