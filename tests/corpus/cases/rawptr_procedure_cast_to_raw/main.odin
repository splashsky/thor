package main
main :: proc() {
p:proc()
r:=cast(rawptr)p
_ = r
}
