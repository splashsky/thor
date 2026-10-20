package main

main :: proc() {
	k := 0
	for ; ; k += 1 {
		_ = undefined
		break
	}
	_ = k
}
