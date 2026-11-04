package main

pointer_result :: proc "contextless" () -> (^int, bool) {return nil, false}
array_result :: proc "contextless" () -> ([3]int, bool) {return {}, false}
any_result :: proc "contextless" () -> (any, bool) {return nil, false}

main :: proc() {
	assert((pointer_result() or_else nil) == nil)
	assert(((pointer_result()) or_else (nil)) == nil)
	assert((array_result() or_else 7) == [3]int{7, 7, 7})
	assert(((array_result()) or_else (7)) == [3]int{7, 7, 7})
	assert((any_result() or_else false).(bool) == false)
}
