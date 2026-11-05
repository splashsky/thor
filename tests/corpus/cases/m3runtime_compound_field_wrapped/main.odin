package p
S :: (struct {x: (int)})
f :: (proc "contextless" (p: (^(S)), y: (int)) {
	((p).x) -= (1)
	((p).x) += (y)
	((p).x) &= (3)
})
