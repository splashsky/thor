package main

Record :: struct { a: [2]int, b: int }

main :: proc() {
	x := 3
	bare := [2][2]int{{x, 1}, {2, (x)}}
	wrapped: [2][2]int = {{(x), 1}, {2, x}}
	record := Record{a = {x, 1}}
	assert(bare[0][0] == 3 && bare[1][1] == 3)
	assert(wrapped[0][0] == 3 && wrapped[1][1] == 3)
	assert(record.a[0] == 3 && record.a[1] == 1 && record.b == 0)
}
