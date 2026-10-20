package main
p :: proc(a: i32, b: i32 = 7) -> i32 {
return a
}
q :: proc(a: string) -> string {
return a
}
mix :: proc{p, q}
main :: proc() {
mix(1, 2, 3)
}
