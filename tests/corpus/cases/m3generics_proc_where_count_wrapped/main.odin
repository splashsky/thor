package main

f :: (proc(a: [($N)]($T)) where (N < 3) {})
main :: proc() {
	items: [2]i32
	(f)((items))
}
