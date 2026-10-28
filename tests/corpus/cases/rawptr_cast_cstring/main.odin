package main
main :: proc() {
p: rawptr
s := cast(cstring)p
_ = s
}
