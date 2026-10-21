package main
foo :: proc(c: int) { _ = c }
main :: proc() {
	foo(context.user_index)
}
