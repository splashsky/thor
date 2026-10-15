package main
import "core:fmt"
identity :: proc(value: $T) -> T { return value }
main :: proc() { fmt.println(identity(i32(42)), identity("value")) }
