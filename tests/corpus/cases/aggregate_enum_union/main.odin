package main

import "core:fmt"

Code :: enum u8 {First, Middle = 4, Last}
Variant :: union {Code, ^int}

main :: proc() {
	v: Variant = Code.Last
	code, ok := v.(Code)
	fmt.println(int(code), ok, size_of(Code))
	n := 9
	v = &n
	p, found := v.(^int)
	fmt.println(p^, found)
}
