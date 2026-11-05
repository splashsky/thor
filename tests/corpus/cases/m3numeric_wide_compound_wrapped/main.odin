package main

combine :: (proc(a, b: (u128)) -> (u128) {
	value := (a)
	(value) -= ((b) & (a))
	(value) += (1)
	(value) *= ((b) | (a))
	(value) |= ((b) ~ (a))
	return (value)
})

main :: proc() {}
