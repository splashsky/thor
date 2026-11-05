package main

small :: (proc(x: (i32)) -> (i32) {
	return (i32)((x) == (0))
})

wide :: (proc(x: (u128)) -> (i128) {
	return (i128)((x) != (0))
})

main :: proc() {}
