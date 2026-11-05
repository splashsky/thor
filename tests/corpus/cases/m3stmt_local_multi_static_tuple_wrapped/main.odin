package p

pair :: proc "contextless" () -> (int, int) {return (1), (2)}
f :: proc "contextless" () {
	@(static) a, b := (pair)()
	_, _ = (a), (b)
}
