package main

main :: proc() {
	Bits :: (struct #raw_union { i: (u32), f: (f32) })
	Vector :: (#simd[(4)](u32))
	bits: (Bits)
	vector: (Vector)
	(bits.i) = (1)
	_ = (bits)
	_ = (vector)
}
