package p

f :: proc(x: (any)) {
	value, ok := ((x).((int)))
	_ = (value)
	_ = (ok)
}

g :: proc(x: ^(any)) #no_type_assert {
	value, ok := ((x).((int)))
	_ = (value)
	_ = (ok)
}
