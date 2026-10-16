package main

import "core:fmt"

Plain :: struct {a: u8, b: u32}
Packed :: struct #packed {a: u8, b: u32}
All :: struct #all_or_none {a: int, b: int}
Simple :: struct #simple {a: int}

main :: proc() {
	a := All{1, 2}
	s := Simple{3}
	fmt.println(size_of(Plain), size_of(Packed), align_of(Packed), offset_of(Packed, b), a.a, a.b, s.a)
}
