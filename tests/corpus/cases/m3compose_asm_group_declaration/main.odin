package main

f :: asm() {}
g :: asm { f }

main :: proc() {
	g()
}
