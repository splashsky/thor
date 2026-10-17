package main

Value :: union {int, string}

f :: proc() {
	a: Value = 7
	b: Value = "s"
	i := 7
	c: Value = i
	d: Value = nil
	p: ^int = nil
	_ = a
	_ = b
	_ = c
	_ = d
	_ = p
}

main :: proc() {
}
