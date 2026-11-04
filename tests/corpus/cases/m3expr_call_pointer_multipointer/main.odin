package main

P :: distinct ^int
M :: distinct [^]int
single :: proc "contextless" (value: P) {}
many :: proc "contextless" (value: M) {}
variadic :: proc "contextless" (values: ..[^]int) {}

main :: proc() {
	p: ^int
	m: [^]int
	single(m)
	(single)(value = m)
	many(p)
	variadic(p)
}
