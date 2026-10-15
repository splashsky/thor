package main
import "core:fmt"
main :: proc() {
	x: f64 = 1.5
	y: f64 = 2.25
	fmt.printf("%.2f %.2f\n", x + y, x * y)
}
