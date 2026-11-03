package main

pair :: proc "contextless" () -> (int, int) {
	return 1, 2
}

bad :: proc "contextless" () {
	_, _ = pair() when true else pair()
}
