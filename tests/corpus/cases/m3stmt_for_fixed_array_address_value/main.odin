package p

E :: enum {A, B}

f :: proc(array: ^[2]int, indexed: ^[E]int, fixed: ^[dynamic; 4]int) {
	for &value in array {value = value + 1}
	#reverse for &value, index in (indexed) {value = value + int(index)}
	for &value in fixed {value = value + 1}
	local: [2]int
	for &value in local {value = value + 1}
	local_fixed: [dynamic; 4]int
	for &value in local_fixed {value = value + 1}
	local_indexed: [E]int
	for &value in local_indexed {value = value + 1}
}

main :: proc() {}
