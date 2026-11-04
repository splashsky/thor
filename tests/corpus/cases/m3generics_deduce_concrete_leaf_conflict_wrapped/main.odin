package main

f :: (proc(x: map[$K]int) {})
main :: proc() {
	items: map[string]i32
	(f)((items))
}
