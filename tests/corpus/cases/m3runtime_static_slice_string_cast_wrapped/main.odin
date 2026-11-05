package p

f :: proc "contextless" (a: ([]u8)) {
	@(static) value := ((string)((a)))
	_ = (value)
}

g :: proc "contextless" (a: ([]u8)) {
	@(static) value := (cast((string))(a))
	_ = (value)
}
