package main
E :: enum { A, B }
main :: proc() {
e := E.A
#partial switch e {
case .A:
_ = 1
}
}
