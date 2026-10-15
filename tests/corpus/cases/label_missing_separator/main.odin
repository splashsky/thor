package main

effect :: proc() {}

main :: proc() {
	exit: {break exit} effect()
}
