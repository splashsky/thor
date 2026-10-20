package main
p :: proc(a: i32) -> i32 {
return a
}
q :: proc(a: string) -> string {
return a
}
mix :: proc{p, q}
main :: proc() {
v := "s"
mix(v, 1, 2)
}
