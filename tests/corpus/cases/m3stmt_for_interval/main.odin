package p

iterate :: proc(start, finish: int) {
	for value, index in 1..<4 {_, _ = value, index}
	for value, index in ((start)..=(finish)) {_, _ = value, index}
}

main :: proc() {iterate(0, 3)}
