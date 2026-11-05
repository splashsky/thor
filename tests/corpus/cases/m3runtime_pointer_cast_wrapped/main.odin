package p
P :: (distinct (^(int)))
U :: (distinct (uintptr))
f :: (proc "contextless" (p: (P), u: (U)) {
	a := (uintptr)((p))
	b := (rawptr)((a))
	c := (P)((u))
	d := (cast(([^](u8)))(p))
	_ = (a)
	_ = (b)
	_ = (c)
	_ = (d)
})
