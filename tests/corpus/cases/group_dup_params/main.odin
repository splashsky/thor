package main
p :: proc(a: i32) -> i32 {
return a
}
q :: proc(a: i32) -> i64 {
return 1
}
mix :: proc{p, q}
main :: proc() {
}
