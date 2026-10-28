package main
main :: proc() {
S :: struct{a:u8, p:rawptr}
x := offset_of(S,p)
_ = x
}
