package p

f :: proc "contextless" () {
	v := (1)
	@(static) p := (&(v))
	_, _ = (p), (v)
}
