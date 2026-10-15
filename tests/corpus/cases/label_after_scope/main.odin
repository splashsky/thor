package main

main :: proc() {
	exit: for {break exit}
	break exit
}
