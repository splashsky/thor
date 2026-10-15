package main
import "core:fmt"
main :: proc() {
	defer fmt.println("first")
	defer fmt.println("second")
	fmt.println("body")
}
