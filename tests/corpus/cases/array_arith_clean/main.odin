package main
main :: proc() {
x: [3]int = {1, 2, 3}
y: [3]int = {4, 5, 6}
z := x + y
w := x - y
v := x * y
u := x / y
m := x % y
_, _, _, _, _ = z, w, v, u, m
}
