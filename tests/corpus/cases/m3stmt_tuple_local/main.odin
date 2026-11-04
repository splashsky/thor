package p

pair :: proc "contextless" () -> (int, int) {
	return 1, 2
}

use_pair :: proc(x: $T, f: proc "contextless" () -> (T, T)) -> T {
	a, b := f()
	_, _ = a, b
	return x
}

main :: proc() {
	_ = use_pair(1, pair)
}
