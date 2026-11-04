package p

iterate :: proc(values: []int) {
	counter := 0
	for counter = 1; value, index in values {_, _, _ = counter, value, index}
	for _ = counter; value in 1..<4 do _ = value
}

main :: proc() {}
