package main
import "core:fmt"
show :: proc{fmt.println}
main :: proc() {
	show(42)
}
