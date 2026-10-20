package main
D :: distinct [3]int
f :: proc(d: D) {
for v in d {
_ = v
}
}
main :: proc() {
d: D = cast(D)[3]int{1, 2, 3}
f(d)
}
