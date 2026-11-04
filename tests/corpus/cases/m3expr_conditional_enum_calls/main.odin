package main

E :: enum {A, B}
fallback :: proc "contextless" () -> E {return .B}

main :: proc() {
	condition := false
	assert((.A if condition else fallback()) == .B)
	assert((((.A)) if condition else ((fallback()))) == .B)
}
