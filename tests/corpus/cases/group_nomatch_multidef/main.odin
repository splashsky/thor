package main
p :: proc(a: i32 = 1, b: string = "hi", c: f64 = 2.5) -> i32 {
return a
}
q :: proc(a: string) -> string {
return a
}
mix :: proc{p, q}
main :: proc() {
mix(1, 2, 3, 4)
}
