package main

E :: enum { A, B }
fixed :: proc "contextless" (p: ^int, s: []int, m: map[int]int, f: proc "contextless"(), e: E, b: bit_set[E], r: rawptr) {}
variadic :: proc "contextless" (values: ..^int) {}
c_variadic :: proc "c" (#c_vararg values: ..^int) {}

main :: proc() {
	fixed(nil, nil, nil, nil, nil, nil, nil)
	fixed(p = (nil), s = nil, m = nil, f = nil, e = nil, b = nil, r = nil)
	variadic(nil, (nil))
	c_variadic(nil)
}
