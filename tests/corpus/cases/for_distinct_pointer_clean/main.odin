package main
D :: distinct [3]int
main :: proc() {
d: D = cast(D)[3]int{1, 2, 3}
p := &d
for v in p {
_ = v
}
}
