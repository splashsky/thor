package main

use :: proc(count := (7), loc := (#caller_location)) {
	_ = (count)
	_ = (loc)
}

main :: proc() {
	(use)()
}
