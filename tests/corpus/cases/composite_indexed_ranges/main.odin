package main

import "core:fmt"

main :: proc() {
	a := [6]int{0 = 1, 2..<4 = 7, 4..=5 = 9}
	b := [?]int{2 = 5, 0 = 3}
	nested := [2][2]int{{1, 2}, {3, 4}}
	fmt.println(a[0], a[1], a[2], a[3], a[4], a[5])
	fmt.println(b[0], b[1], b[2], len(b), nested[1][0])
}
