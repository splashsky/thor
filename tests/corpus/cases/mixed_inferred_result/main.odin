package main
import "core:fmt"
f :: proc() -> (ok := true) { return true }
main :: proc() {
	fmt.println(f())
}
