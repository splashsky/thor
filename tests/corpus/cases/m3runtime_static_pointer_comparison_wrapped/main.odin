package p

f :: proc "contextless" (p: ^(int), r: (rawptr)) {
	@(static) value := ((p) == (r))
	_ = (value)
}
