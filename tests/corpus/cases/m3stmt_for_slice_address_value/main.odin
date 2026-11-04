package p

f :: proc(values: []int, pointer: ^[]int) {
	for &value, index in values {
		value = value + index
	}
	#reverse for &value in pointer {
		value = value + 1
	}
}

main :: proc() {}
