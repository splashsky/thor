package p

f :: proc "contextless" () {
	a, b: (int)
	(a), (b) = (1), (2)
	_, _ = (a), (b)
}
