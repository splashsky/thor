package main

f :: (proc(a: [($N)](int)) -> int {return N})
main :: proc() {
	a: [3]int
	_ = (f)((a))
}
