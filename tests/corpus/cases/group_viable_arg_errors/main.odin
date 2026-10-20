package main
p :: proc(a: i32, b: i32, c: i32) -> i32 {
return a
}
q :: proc(a: string) -> string {
return a
}
mix :: proc{p, q}
main :: proc() {
mix(1, "s", 3.5)
}
