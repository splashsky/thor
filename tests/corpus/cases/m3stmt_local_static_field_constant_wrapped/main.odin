package p

S :: (struct {value: int})

f :: proc "contextless" () {
	@(static) x := ((S{(1)}).value)
	_ = (x)
}
