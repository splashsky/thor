package main

f :: (proc(x: map[$T]T) {})
main :: proc() {
	items: map[string]int
	(f)((items))
}
