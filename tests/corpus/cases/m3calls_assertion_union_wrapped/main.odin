package p

U :: (union {(int), (string)})
f :: proc "contextless" (v: (U)) #no_type_assert {
	x := ((v).((int)))
	y, ok := ((v).((int)))
	if (ok) { _ = (x) + (y) }
}
h :: proc "contextless" (v: ^(U)) #no_type_assert {
	x := ((v).((int)))
	_ = (x)
}
