package main

outer :: proc() {
	inner :: proc() {}
	inner()
}

main :: proc() {
	outer()
}
