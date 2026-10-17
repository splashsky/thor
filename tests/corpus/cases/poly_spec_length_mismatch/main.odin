package main

get :: proc(a: $T/[2]$E) -> E {
	return a[0]
}

main :: proc() {
	x := get([3]int{1, 2, 3})
	_ = x
}
