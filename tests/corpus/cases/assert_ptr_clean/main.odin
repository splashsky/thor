package main
U :: union{int, string}
main :: proc() {
u: U = 7
pu := &u
x := pu.(int)
_ = x
}
