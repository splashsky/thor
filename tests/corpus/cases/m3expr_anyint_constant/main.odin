package main

E :: enum u8 {Zero, Max = 255}
f :: proc "contextless" (#any_int n: i8) -> i8 {return n}
v :: proc "contextless" (#any_int n: i8, rest: ..int) -> i8 {return n}
g :: proc "contextless" (#any_int n: i16) -> i16 {return n}

main :: proc() {
	assert(f(i16(127)) == 127)
	assert((f)((i16(-128))) == -128)
	assert(f(n = i16(127)) == 127)
	assert(v(i16(-128)) == -128)
	assert(g(E.Max) == 255)
}
