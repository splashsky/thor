package p

f :: proc "contextless" (v: (any)) #no_type_assert {
	x, ok := ((v).((int)))
	if (ok) { _ = (x) + (1) }
	_, ok2 := ((v).((int)))
	_ = (ok2)
}
