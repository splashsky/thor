package p

E :: enum { A = 42, B }
x :: E.A
#assert(type_of(E.A) == E)
f :: proc(value: E) {
	_ = value == E.A
}
