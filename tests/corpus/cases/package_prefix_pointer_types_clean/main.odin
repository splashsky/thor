package main
Pointer :: ^int
Raw :: distinct rawptr
Choice :: union {^int, rawptr}
f :: proc(#no_alias p: ^int) {}
main :: proc() {}
