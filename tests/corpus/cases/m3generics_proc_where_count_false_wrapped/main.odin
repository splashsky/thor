package main

f :: (proc(a: [($N)]($T)) where (N < 3) {})
main :: proc() {
	items: [3]i32
	(f)((items))
}
