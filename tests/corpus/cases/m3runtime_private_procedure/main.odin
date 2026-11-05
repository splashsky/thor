package main

@private
hidden :: proc() {}
@(private, require_results)
value :: proc() -> int { return 1 }

main :: proc() {
	hidden()
	_ = value()
}
