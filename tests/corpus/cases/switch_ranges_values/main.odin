package main

import "core:fmt"

Point :: struct {x: int}

main :: proc() {
	switch 3 {
	case 0..<3:
		fmt.println("exclusive")
	case 3..=4:
		fmt.println("inclusive")
	}
	switch (Point{1}) {
	case Point{1}:
		fmt.println("point")
	}
	s := bit_set[0..<3]{1}
	switch {
	case 1 in s:
		fmt.println("member")
	case:
		fmt.println("default")
	}
}
