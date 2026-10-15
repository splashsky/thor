package main
import "core:fmt"
Pair :: struct { x, y: i32 }
change :: proc(value: ^Pair) { value.x += value.y }
main :: proc() {
	value := Pair{3, 8}
	change(&value)
	fmt.println(value.x, value.y)
}
