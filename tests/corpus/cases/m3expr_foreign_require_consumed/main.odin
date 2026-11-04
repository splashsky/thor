package main

foreign {
	@(require_results) value :: proc "c" () -> int ---
}

use :: proc(x: int) {}
returned :: proc() -> int { return (value()) }

main :: proc() {
	_ = value()
	x := (value())
	use(value())
	use(x = (value()))
	_ = x
}
