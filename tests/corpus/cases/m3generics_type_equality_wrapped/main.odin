package main

main :: proc() {
	#assert((int) == (int))
	#assert((int) != (i32))
	#assert(!((int) == (i32)))
}
