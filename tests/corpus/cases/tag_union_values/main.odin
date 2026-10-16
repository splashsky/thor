package main

import "core:fmt"

Choice :: union #no_nil #align(16) {int, string}
Shared :: union #shared_nil {^int, ^string}

main :: proc() {
	c: Choice = 7
	v, ok := c.(int)
	n := 9
	s: Shared = &n
	p, found := s.(^int)
	fmt.println(v, ok, align_of(Choice), p^, found)
}
