package main
S :: struct {x: int}
main :: proc() {
	#assert([2]S{S{1}, S{1}} == S{1})
}
