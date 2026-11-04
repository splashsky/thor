package p

check :: proc(x: $T) -> (a: T, b: T) {
	v := x == x
	w := x == x
	return v, w
}

main :: proc() {
	_, _ = check(1)
}
