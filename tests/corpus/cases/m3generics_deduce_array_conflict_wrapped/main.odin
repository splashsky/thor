package main

first :: (proc(x: [2]$T) -> T {return x[0]})
main :: proc() {
	items: [3]i32 = {2, 3, 4}
	_ = (first)((items))
}
