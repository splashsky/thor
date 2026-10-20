package main

main :: proc() {
	C :: nosuch
	D :: C
	_, _ = C, D
}
