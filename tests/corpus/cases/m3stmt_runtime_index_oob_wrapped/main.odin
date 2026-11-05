package p

f :: proc "contextless" (a: ([2]int)) -> int {
	return ((a)[(2)])
}
