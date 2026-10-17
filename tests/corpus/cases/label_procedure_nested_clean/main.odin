package main

main :: proc() {
	count := 0
	work :: proc(step: int) {
		_ = step
	}
again: for {
		if count == 2 {
			break again
		}
		count = count + 1
	}
	work(count)
}
