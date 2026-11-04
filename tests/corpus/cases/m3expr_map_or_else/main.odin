package main

main :: proc() {
	m := make(map[int]int)
	defer delete(m)
	m[1] = 0
	key := 1
	assert((m[key] or_else 5) == 0)
	assert((((m)[(key)]) or_else (5)) == 0)
	assert((m[2] or_else 5) == 5)
	assert((((m)[(2)]) or_else (5)) == 5)
}
