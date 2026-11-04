package main

first :: (proc(x: [2]$T) -> T {return x[0]})
main :: proc() {
	items: [2]i32 = {2, 3}
	result: i32 = (first)((items))
	_ = result
}
