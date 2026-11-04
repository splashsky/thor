package main

Choice :: enum {Apple, Count}

main :: proc() {
	_ = Choice.Missing
	_ = (Choice).Aple
}
