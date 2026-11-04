package p

Record :: struct {x: int}

make_local :: proc(s: $T) {
	a: T = {s.x}
	b: T = {x = s.x}
	_, _ = a, b
}

main :: proc() {
	make_local(Record{1})
}
