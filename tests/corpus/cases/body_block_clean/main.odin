package main

f :: proc() {
	exit: {
		x := 1
		_ = x
		break exit
	}
	_ = 1
}

main :: proc() {
}
