package main

E :: enum {Uniform, Cryptographic, Resettable}
S :: bit_set[E]

update :: proc(p: ^S) {
	(p^) += ({(.Missing)})
}

main :: proc() {}
