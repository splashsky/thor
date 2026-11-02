package main
import "core:fmt"
quiet :: proc "c"() {}
value :: proc "c"() -> i32 { return 42 }
dead :: proc "c"() -> i32 { return 99 }
main :: proc() { quiet(); fmt.println(value()) }
