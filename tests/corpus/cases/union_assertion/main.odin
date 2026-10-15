package main
import "core:fmt"
Value :: union { i32, string }
main :: proc() {
	value := Value(i32(7))
	number, ok := value.(i32)
	fmt.println(number, ok)
}
