package main

my_asm :: asm() -> (a, b: i32) {
}

main :: proc() {
	a, b := my_asm()
	_ = a
	_ = b
}
