package main

E :: enum {Uniform, Cryptographic, Resettable}
S :: bit_set[E]

update :: proc(p: ^S, value: int) {
	(p^) += ({(value)})
}

main :: proc() {}
