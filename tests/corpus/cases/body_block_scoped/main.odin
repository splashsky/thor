package main

f :: proc() {
	exit: {
		x := 1
		break exit
	}
	_ = x
}

main :: proc() {
}
