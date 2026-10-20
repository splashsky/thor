package main

main :: proc() {
	p := &foo().x
	_ = p
}
