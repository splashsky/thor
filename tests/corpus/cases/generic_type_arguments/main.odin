package main

import "core:fmt"

Counter :: distinct int
identity :: proc($T: typeid, value: T) -> T {return value}
integer :: proc($T: typeid/int, value: T) -> T {return value}

main :: proc() {
	fmt.println(identity(int, 3), identity(string, "text"))
	fmt.println(integer(int, 4), integer(Counter, Counter(5)))
}
