package main

import "core:fmt"

main :: proc() {
	for do break
	for {break}
	i := 0
	for ;; i += 1 {
		if i == 2 do break
	}
	fmt.println(i)
	s := bit_set[0..<3]{1}
	for (1 in s) {
		fmt.println("member")
		s -= {1}
	}
	for i := 0; i < 2; i += 1 do fmt.println("step", i)
	for ; false; {}
}
