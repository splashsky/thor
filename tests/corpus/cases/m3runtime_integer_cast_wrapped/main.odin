package p
A :: (distinct (i32))
f :: (proc "contextless" (v: ([](int)), x: (A), b: (bool)) {
	n := (u64)((len)((v)))
	_ = (n)
	_ = (u8)((x))
	_ = (bool)((x))
	_ = (int)((b))
	_ = (cast((i8))(x))
})
