package p

E :: enum { A, B }
f :: proc() {
	_ = E.A == (.A)
	_ = (.A) == E.B
	_ = (.A) if true else E.B
	_ = E.A if true else (.B)
}
