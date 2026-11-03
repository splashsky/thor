package main

pair :: proc() -> (first: u8, second: u32) { return 1, 2 }
consume :: proc(a: u8, b: u32) {}

main :: proc() {
	values := struct {a: u8, b: u32}{1, 2}
	a, b := expand_values(values)
	consume(a, b)
	consume(pair())
	array: [2]int = compress_values(3, 4)
	x, y := expand_values(array)
	_ = x
	_ = y
}
