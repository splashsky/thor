package p
S :: (struct {value: (int)})
f :: (proc "contextless" (p: (^(int)), s: ([](int)), v: (S)) {
	x := (p)
	_ = (x)
	y := (s)
	_ = (y)
	z := (v)
	_ = (z)
})
