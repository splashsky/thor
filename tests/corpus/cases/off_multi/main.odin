package main
pair :: proc() -> (int, int) {
return 1, 2
}
S :: struct { x: int }
main :: proc() {
	n := offset_of(pair(), x)
	_ = n
}
