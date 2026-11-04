package main

fixed :: proc "contextless" (value: rawptr) {}
pair_args :: proc "contextless" (a, b: rawptr) {}
variadic :: proc "contextless" (values: ..rawptr) {}
c_variadic :: proc "c" (#c_vararg values: ..rawptr) {}
pair :: proc "contextless" () -> (^int, [^]int) { return nil, nil }

main :: proc() {
	p: ^int
	m: [^]int
	fixed(p)
	fixed(value = m)
	variadic(p, m)
	c_variadic(p, m)
	pair_args(pair())
	variadic(pair())
}
