package main

f :: (proc(x: [dynamic][]$T) -> int {return len(x)})
main :: proc() {
	items: [dynamic][]i32
	_ = (f)((items))
}
