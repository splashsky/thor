package main

take_two :: proc(a: [2]$T) -> T {
	return a[0]
}

main :: proc() {
	x := take_two([3]int{1, 2, 3})
	_ = x
}
