package p
S :: (struct {x: (int)})
U :: (union {})
f :: (proc "contextless" () {
	a: (int)
	_ = (a)
	p: (^(int))
	_ = (p)
	s: (S)
	_ = (s)
	u: (U)
	_ = (u)
})
