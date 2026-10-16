package main
import "core:fmt"
combine_int :: proc(x, y: int) -> int { return x * 10 + y }
combine_f32 :: proc(x: f32) -> int { return int(x) }
combine :: proc{combine_int, combine_f32}
main :: proc() {
	fmt.println(combine(1, 2), combine(3.5))
}
