package main
import "core:fmt"
quiet :: proc "c"() {}
main :: proc() { fmt.print("before"); quiet(); fmt.println(" after") }
