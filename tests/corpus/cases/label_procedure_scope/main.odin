package main

main :: proc() {
	exit: for {
		nested :: proc() {break exit}
		nested()
		break exit
	}
}
