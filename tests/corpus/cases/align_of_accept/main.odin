package main
S :: struct { a: u8, b: int }
main :: proc() {
y := align_of(S)
_ = y
}
