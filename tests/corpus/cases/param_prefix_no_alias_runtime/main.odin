package main

import "core:fmt"

calls: int

touch :: proc(#no_alias p: ^int, n: int) {
	p^ += n
	calls += 1
}

main :: proc() {
	x := 3
	touch(&x, 4)
	callback: proc(#no_alias ^int, int) = touch
	callback(&x, 5)
	fmt.println(x, calls)
}
