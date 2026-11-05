package main
import "core:fmt"
f :: (proc(value: (bool), message := (#caller_expression(value)), extra: (int) = (1)) {fmt.printf("[%s]\n", (message))})
h :: (proc(x: (int) = (1), message := (#caller_expression(x))) {fmt.printf("[%s]\n", (message))})
w :: (proc(x: (int), message := (#caller_expression)) {fmt.printf("[%s]\n", (message))})
v :: (proc(x: (int), args: ..(int), message := (#caller_expression(x))) {fmt.printf("[%s]\n", (message))})
main :: (proc() {
	a := (1)
	(f)(((a) + (2)) != (0), extra = (2))
	(f)(value = ((a) == (1)))
	(h)()
	(w)((1) + (2))
	(v)((1), (2), (3))
})
