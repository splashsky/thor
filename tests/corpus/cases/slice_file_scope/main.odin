package main

arr : [5]int

a := arr[1:3]

b := arr[:]

main :: proc() {
	_, _ = a, b
}
