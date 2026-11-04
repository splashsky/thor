package p

many :: proc() -> (x: int, y: int) {
	return 1, 2, 3
}

few :: proc() -> (x: int, y: int, z: int) {
	return 1, 2
}

single :: proc() -> int {
	return 1, 2
}

main :: proc() {
	return 1, 2
}
