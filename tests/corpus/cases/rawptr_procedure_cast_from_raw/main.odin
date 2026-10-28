package main
main :: proc() {
r:rawptr
p:=cast(proc())r
_ = p
}
