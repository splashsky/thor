package main

Raw_Float :: struct #raw_union {value: f32}

main :: proc() {
	a, b: Raw_Float
	_ = a == b
}
