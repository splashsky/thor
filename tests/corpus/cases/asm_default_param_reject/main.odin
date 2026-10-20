package main

my_asm :: asm(x := 3) -> i32 {
}

main :: proc() {
	x := my_asm()
}
