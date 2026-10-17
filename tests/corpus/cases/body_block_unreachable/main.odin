package main

effect :: proc() {}

f :: proc() {
	exit: {
		break exit
		effect()
	}
}

main :: proc() {
}
