package main

foo :: proc() -> (res: int) {
	res = 0
	res := 1
	res := 2
	return res
}

main :: proc() {
	_ = foo()
}
