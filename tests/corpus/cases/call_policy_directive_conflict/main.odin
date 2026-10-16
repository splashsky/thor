package main
my_proc :: proc(x: int) -> int { return x + 1 }
main :: proc() {
	#force_inline #force_no_inline my_proc(41)
}
