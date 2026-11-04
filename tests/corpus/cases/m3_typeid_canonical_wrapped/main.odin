package main

import "core:fmt"

Named :: distinct int
Record :: struct {x: i32}
Box :: struct($T: typeid, $N: int) {value: [N]T}

main :: proc() {
	fmt.println(transmute(u64)typeid_of((int)))
	fmt.println(transmute(u64)typeid_of((Named)))
	fmt.println(transmute(u64)typeid_of((Record)))
	fmt.println(transmute(u64)typeid_of((Box((int), (4)))))
	fmt.println(transmute(u64)typeid_of((struct {x: i32})))
	fmt.println(transmute(u64)typeid_of((struct #align(4) {x: i32})))
	fmt.println(transmute(u64)typeid_of((^int)))
	fmt.println(transmute(u64)typeid_of((proc(first: int) -> int)))
}
