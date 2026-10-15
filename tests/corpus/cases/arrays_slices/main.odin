package main
import "core:fmt"
main :: proc() {
	values := [4]int{2, 4, 6, 8}
	view := values[1:3]
	view[0] = 9
	fmt.println(values[1], len(view), view[1])
}
