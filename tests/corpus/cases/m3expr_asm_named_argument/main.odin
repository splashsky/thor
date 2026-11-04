package main

f :: proc(value: int) {}

main :: proc() {
	f(value = asm {1})
	f(value = asm() {})
}
