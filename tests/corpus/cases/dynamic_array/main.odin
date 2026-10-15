package main
import "core:fmt"
main :: proc() {
	values := make([dynamic]int)
	defer delete(values)
	append(&values, 3, 5, 7)
	fmt.println(len(values), values[0] + values[2])
}
