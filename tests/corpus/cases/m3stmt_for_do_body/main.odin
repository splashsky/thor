package p

E :: enum {A, B}

iterate :: proc(values: map[int]bool, set: bit_set[E]) {
	for i in 0..<3 do _ = i
	for value, index in "ab" do _, _ = value, index
	#reverse for value in "ab" do _ = value
	for key, value in values do _, _ = key, value
	for value in set do _ = value
	for value in E do _ = value
}

main :: proc() {}
