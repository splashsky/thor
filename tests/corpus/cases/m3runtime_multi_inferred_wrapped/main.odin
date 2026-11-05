package p
E :: (enum {A, B})
pair :: (proc "contextless" () -> (([](int)), (E)) {return (nil), (E.A)})
f :: (proc "contextless" (p: ([](int)), e: (E)) {
	a, b := (pair)()
	_ = (a)
	_ = (b)
	c, d := (p), (e)
	_ = (c)
	_ = (d)
})
