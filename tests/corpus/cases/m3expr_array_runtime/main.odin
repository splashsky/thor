package p

f :: proc(x: int) {
	_ = [2]int{1, x}
	value: [2]int = {1, x}
	_ = value
}
