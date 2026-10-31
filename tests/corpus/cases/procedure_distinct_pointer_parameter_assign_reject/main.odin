package main
Pointer :: distinct ^int
Nested :: distinct Pointer
f :: proc(value: Nested) { value = value }
main :: proc() {}
