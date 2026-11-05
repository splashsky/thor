package main

shift :: proc(value: i128, amount: u8) -> i128 {
	x := (value)
	(x) <<= (1)
	(x) >>= (amount)
	return (x)
}

main :: proc() {}
