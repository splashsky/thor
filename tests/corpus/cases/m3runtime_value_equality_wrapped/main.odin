package p
P :: (proc "contextless" ())
S :: (bit_set[(0)..<(4)])
f :: (proc "contextless" (a, b: (typeid), p, q: (^(int)), x, y: (S), r, s: (P)) -> (bool) {
	return ((a) == (b)) && ((p) != (q)) && ((x) == (y)) && ((r) != (s))
})
