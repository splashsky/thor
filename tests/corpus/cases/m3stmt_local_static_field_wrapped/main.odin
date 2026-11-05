package p

S :: (struct {value: int})

f :: proc "contextless" (s: (S)) {
	@(static) x := ((s).value)
	_ = (x)
}
