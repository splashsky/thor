package main
f :: proc($N: int) -> [N]int {
v: [N]int
return v
}
main :: proc() {
x := f(3)
_ = x
}
