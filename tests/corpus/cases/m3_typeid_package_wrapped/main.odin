package main
import "core:fmt"
import "./dir/child"

E :: enum {A}
main :: proc() {
	fmt.println(transmute(u64)typeid_of((E)))
	fmt.println(transmute(u64)typeid_of((child.E)))
}
