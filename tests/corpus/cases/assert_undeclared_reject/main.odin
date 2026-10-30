package main
U :: union{int, string}
main :: proc() {
u: U = 7
x := u.(nosuch)
_ = x
}
