package main
foo :: proc "contextless" () {
	_ = context
}
main :: proc() { foo() }
