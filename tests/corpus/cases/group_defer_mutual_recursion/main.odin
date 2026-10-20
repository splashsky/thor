package main

a :: proc() {
	b()
}

b :: proc() {
	a()
}

main :: proc() {
	a()
}
