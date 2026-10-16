package main
import "core:fmt"
my_proc :: proc(x: int) -> int { return x + 1 }
main :: proc() {
	y := #force_inline my_proc(41)
	fmt.println(y)
}
