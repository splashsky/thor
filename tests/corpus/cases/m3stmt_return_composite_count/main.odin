package p

f :: proc(x: [2]int) -> (int, int) {
	return x
}

g :: proc(x: ^[]bool) -> (int, int) {
	return x
}

h :: proc(x: map[int]bool) -> (int, int) {
	return x
}

main :: proc() {}
