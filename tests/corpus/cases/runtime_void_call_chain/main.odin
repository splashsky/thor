package main
import "core:fmt"
quiet :: proc "c"() {}
relay :: proc "c"() { quiet() }
main :: proc() { fmt.print("before"); relay(); fmt.println(" after") }
