package main

E :: enum u8 {Zero, Max = 255}

f :: proc "contextless" (#any_int n: i8) -> i8 {return n}
v :: proc "contextless" (#any_int n: i8, rest: ..int) -> i8 {return n}
pair :: proc "contextless" () -> (i16, bool) {return 1, true}
take_pair :: proc "contextless" (#any_int n: i8, ok: bool) -> bool {return n == 1 && ok}

main :: proc() {
	n: i16 = 258
	e: E = .Max
	assert(f(n) == 2)
	assert((f)((n)) == 2)
	assert(f(n = n) == 2)
	assert((f)(n = (n)) == 2)
	assert(v(n, 1) == 2)
	assert(v(n = n) == 2)
	assert(f(e) == -1)
	assert(take_pair(pair()))
}
