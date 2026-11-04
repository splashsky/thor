package main

f :: (proc(x: [dynamic][]$T) -> int {return len(x)})
main :: proc() {
	items: [2][]i32
	_ = (f)((items))
}
