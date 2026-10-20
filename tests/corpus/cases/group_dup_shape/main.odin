package main
p :: proc(a: i32) -> i32 {
return a
}
q :: proc(a: i32) -> i32 {
return a
}
mix :: proc{p, q}
main :: proc() {
a := mix(1)
_ = a
}
