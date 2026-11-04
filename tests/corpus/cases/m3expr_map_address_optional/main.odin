package main

main :: proc() {
	m := make(map[int]int)
	defer delete(m)
	m[1] = 42
	present := &m[1] or_else nil
	missing := (&(m[2])) or_else nil
	assert(present != nil && present^ == 42)
	assert(missing == nil)
}