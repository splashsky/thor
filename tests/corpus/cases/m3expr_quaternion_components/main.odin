package main

Named :: distinct quaternion128

main :: proc() {
	q: quaternion128 = quaternion(w = 1, x = 2, y = 3, z = 4)
	#assert(type_of(q.x) == f32)
	#assert(type_of(q.y) == f32)
	#assert(type_of(q.z) == f32)
	#assert(type_of(q.w) == f32)
	assert(q.w == 1 && q.x == 2 && q.y == 3 && q.z == 4)
	q.x = 5
	p := &q
	p.w = 6
	assert(q.x == 5 && q.w == 6)
	n: Named
	#assert(type_of(n.x) == f32)
	a: quaternion64
	b: quaternion256
	#assert(type_of(a.x) == f16)
	#assert(type_of(b.x) == f64)
}
