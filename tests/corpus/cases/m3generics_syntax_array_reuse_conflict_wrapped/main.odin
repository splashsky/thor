package main

f :: (proc(a: [($N)]($T), b: [(N)](T)) {})
main :: proc() {
	a: [2]i32
	b: [3]i32
	(f)((a), (b))
}
