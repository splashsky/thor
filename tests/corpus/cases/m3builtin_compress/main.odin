package main

#assert(compress_values(7) == 7)

Array :: distinct [3]i32

check :: proc(x: int) {
	single := compress_values(x)
	same := compress_values(x, x, x)
	mixed := compress_values(x, true, x)
	hinted: Array = compress_values(1, 2, 3)
	_ = same
	_ = mixed
	_ = single
	_ = hinted
}

main :: proc() {}
