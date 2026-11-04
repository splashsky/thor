package main

length :: (proc(a: [($N)]($T)) -> int {return N})
main :: proc() {
	items: [3]i32
	result: int = (length)((items))
	_ = result
}
