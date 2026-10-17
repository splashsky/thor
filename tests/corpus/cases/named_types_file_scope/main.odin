package main

Vec :: struct{x, y: int}

v : Vec

w := v.x

My_Int :: int

n : My_Int

main :: proc() {
	_, _ = w, n
}
