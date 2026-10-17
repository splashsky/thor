package main

work :: proc() -> int {
	when true {
		return 1
	}
}

main :: proc() {
	_ = work()
}
