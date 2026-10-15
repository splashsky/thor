package main

import "core:fmt"

Box :: struct(T: typeid) {value: T}
Pair :: struct($T, $U: typeid) {first: T, second: U}
Choice :: union(T: typeid) {T, string}
Count :: distinct int
Special :: struct(T: typeid/int) {value: T}

main :: proc() {
	b := Box(int){3}
	p := Pair(int, string){4, "text"}
	c: Choice(int) = 5
	v, ok := c.(int)
	s := Special(Count){6}
	fmt.println(b.value, p.first, p.second, v, ok, s.value)
}
