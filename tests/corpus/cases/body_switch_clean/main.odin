package main

work :: proc(a: int) -> int {
	switch a {
	case 1, 2:
		return 1
	case:
		return 2
	}
}

main :: proc() {
	_ = work(1)
}
