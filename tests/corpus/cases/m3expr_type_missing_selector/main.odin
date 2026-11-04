package main

Record :: struct { apple: int }
Values :: [3]int
Choice :: union {int, string}

main :: proc() {
	_ = Record.apple
	_ = Values.missing
	_ = Choice.missing
	_ = (int).missing
}
