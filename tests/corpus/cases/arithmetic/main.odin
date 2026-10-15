package main
import "core:fmt"
main :: proc() {
	a: i64 = -17
	b: i64 = 5
	fmt.printf("%d %d %d %d\n", a / b, a % b, a %% b, (a + b) * 2)
}
