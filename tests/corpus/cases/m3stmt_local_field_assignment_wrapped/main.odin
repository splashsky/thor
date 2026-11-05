package p

S :: struct {value: int}

f :: proc "contextless" () -> (s: S) {
	(((s).value)) = (2)
	return
}
