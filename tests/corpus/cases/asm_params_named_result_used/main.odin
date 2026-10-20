package main

my_asm :: asm(x: i32) -> (y: i32) {
}

main :: proc() {
	y := my_asm(1)
	_ = y
}
