package main

main :: proc() {
	m := make(map[int]int)
	defer delete(m)
	m[1] = 7
	p := &m
	key := 1
	assert(m[key] == 7)
	assert((m)[(key)] == 7)
	assert(p[key] == 7)
	assert(m[2] == 0)
}
