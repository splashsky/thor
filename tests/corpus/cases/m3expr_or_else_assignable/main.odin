package main

pointer_result :: proc "contextless" () -> (rawptr, bool) {return nil, false}
array_result :: proc "contextless" () -> ([3]int, bool) {return {}, false}

main :: proc() {
	n := int(7)
	p := &n
	assert((pointer_result() or_else p) == rawptr(p))
	assert(((pointer_result()) or_else (p)) == rawptr(p))
	assert((array_result() or_else n) == [3]int{7, 7, 7})
}
