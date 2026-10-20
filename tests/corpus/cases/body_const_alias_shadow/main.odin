package main

foo :: proc() -> (res: int) {
	res :: int
	return 1
}

main :: proc() {
	_ = foo()
}
