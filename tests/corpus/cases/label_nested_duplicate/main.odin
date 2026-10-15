package main

main :: proc() {
	exit: {
		exit: {break exit}
		break exit
	}
}
