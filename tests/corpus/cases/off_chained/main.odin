package main
S :: struct { a: int }
T :: struct { s: S }
main :: proc() {
	t: T
	n := offset_of(t.s.a)
	_ = n
	_ = t
}
