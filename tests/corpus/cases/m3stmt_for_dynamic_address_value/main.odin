package p

f :: proc(items: [dynamic]int, pointer: ^[dynamic]int) {
	for &value, index in items {value = value + index}
	#reverse for &value in (pointer) {value = value + 1}
}

main :: proc() {}
