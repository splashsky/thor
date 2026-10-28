package main
D :: distinct rawptr
P :: distinct ^int
U :: union {^int, rawptr}
T :: ^int
f :: proc(#no_alias p: [dynamic]int) {}
main :: proc() {}
