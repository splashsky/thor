package main
when true {
	@(marker) A :: 1
}
main :: proc() { #assert(A == 1) }
