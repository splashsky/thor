package main

foo :: proc() -> (res: int) {
	res := 2
	return res
}

main :: proc() {
	_ = foo()
}
