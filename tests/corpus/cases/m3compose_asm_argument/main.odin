package main

f :: proc(x: int) {}

main :: proc() {
	f(asm { missing })
	f((asm { missing }))
	f(asm() { not_a_mnemonic })
}
