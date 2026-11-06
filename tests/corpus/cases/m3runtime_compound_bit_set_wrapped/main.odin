package main

E :: enum {Uniform, Cryptographic, Resettable}
S :: bit_set[E]

update :: proc(p: ^S, other: S) {
	(p^) += ({(.Uniform), (.Cryptographic), (.Resettable)})
	(p^) -= ({(.Uniform)})
	(p^) &= (other)
	(p^) |= ({(.Resettable)})
	(p^) ~= (other)
	(p^) &~= (other)
}

main :: proc() {}
