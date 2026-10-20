package main
p :: proc(_: i32 = 7) -> i32 {
return 1
}
q :: proc(a: string) -> string {
return a
}
mix :: proc{p, q}
main :: proc() {
mix(1, 2, 3)
}
