package main
p :: proc(a: i32, b: i32) -> i32 {
return a
}
q :: proc(a: i32, b: string) -> i32 {
return a
}
mix :: proc{p, q}
main :: proc() {
mix("s", "s")
}
