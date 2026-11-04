package main

E :: enum i8 {Low = -2, High = 3}
S :: bit_set[E]
values :: S{.Low}

main :: proc() {
	_ = E(-3) in values
	_ = (E(4)) in (values)
}
