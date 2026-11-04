package main

Base :: struct { value: int }
Derived :: struct { padding: int, using base: Base }
Take_Base :: distinct proc(^Base)
Take_Derived :: distinct proc(^Derived)

main :: proc() {
	base: Take_Base
	derived: Take_Derived
	base = derived
	_ = base
}
