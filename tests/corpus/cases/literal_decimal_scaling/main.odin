package main
import "core:fmt"
main :: proc() {
	value := 1.2_5e_2
	fmt.println(value == 125, 2.5e-2 == 0.025)
}
