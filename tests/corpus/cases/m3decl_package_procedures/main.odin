package main

worker :: proc() {}
first, second :: (proc() {}), 3
when true {
	active :: proc() {}
} else {
	inactive :: proc() {}
}

main :: #force_inline proc() {}
