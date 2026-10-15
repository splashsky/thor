package main
import "core:fmt"
combine :: proc(a: int, b: int = 4) -> (sum: int, product: int) { return a + b, a * b }
main :: proc() {
	a, b := combine(3)
	c, d := combine(b = 5, a = 2)
	fmt.println(a, b, c, d)
}
