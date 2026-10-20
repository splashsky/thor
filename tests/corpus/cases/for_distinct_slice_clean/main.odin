package main
D :: distinct []int
f :: proc(d: D) {
for i, v in d {
_, _ = i, v
}
}
main :: proc() {
d: D = cast(D)[]int{1}
f(d)
}
