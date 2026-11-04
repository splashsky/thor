package main

ok :: proc() -> bool {return true}

main :: proc() {
	ok() or_else unreachable()
	((ok())) or_else ((unreachable()))
}