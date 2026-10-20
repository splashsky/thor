package main

h1 :: proc(x: ^int, y: int) {}
h2 :: proc(x: ^string, y: int) {}
H :: proc{h1, h2}

main :: proc() {
	i := 1
	j := 2
	H(i, y = j)
}
