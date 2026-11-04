package main

f :: proc "contextless" (p: ^int = nil) -> bool {
	return p == nil
}

g :: proc "contextless" (p: ^int = (nil), values: ..int) -> bool {
	return p == nil && len(values) == 0
}

main :: proc() {
	assert(f())
	assert((f)())
	assert(g())
	assert((g)())
}
