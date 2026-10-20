package main

foo :: proc() -> (res: int) {
	res := proc() -> int {
		_ = nosuch
		return 1
	}
	return res()
}

main :: proc() {
	_ = foo()
}
