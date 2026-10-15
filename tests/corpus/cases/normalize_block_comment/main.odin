package main
import "core:fmt"
main :: proc() {
	value := 1 /* inside
comment */ + 2
	fmt.println(value)
}
