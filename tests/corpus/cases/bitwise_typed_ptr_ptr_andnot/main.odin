package main
E :: enum {A,B}
main :: proc() {
a,b:^int
_ = a &~ b
}
