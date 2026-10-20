package main
p :: proc(a: i32) -> i32 {
return a
}
q :: proc(a: [4]i32) -> i32 {
return a[0]
}
mix :: proc{p, q}
main :: proc() {
mix()
}
