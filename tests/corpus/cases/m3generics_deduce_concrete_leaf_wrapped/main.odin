package main

f :: (proc(x: map[$K]int) {})
main :: proc() {
	items: map[string]int
	(f)((items))
}
