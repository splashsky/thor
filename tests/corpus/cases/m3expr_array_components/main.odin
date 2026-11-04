package main

main :: proc() {
	v := [3]int{4, 5, 6}
	v.g = 9
	assert(v.y == 9)
	p := &v
	p.z = 8
	assert(v.b == 8)
}
