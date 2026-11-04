package main

E :: enum {A, B}
Flags :: bit_set[E]

main :: proc() {
	flags: Flags = (.A)
	_ = flags
}
