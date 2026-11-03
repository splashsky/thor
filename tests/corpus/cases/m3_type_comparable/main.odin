package main

Record :: struct {number: f32, text: string}
Raw_Integer :: struct #raw_union {value: int}
Raw_Simple :: struct #raw_union #simple {value: f32}

main :: proc() {
	a, b: Record
	c, d: Raw_Integer
	e, f: Raw_Simple
	_ = a == b
	_ = c == d
	_ = e == f
}
