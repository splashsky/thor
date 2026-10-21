package main
foo :: proc "c" () {
	_ = context
}
main :: proc() { foo() }
