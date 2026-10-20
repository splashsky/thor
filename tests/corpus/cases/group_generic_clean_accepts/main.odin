package main
p :: proc(a: string, b: string) -> string {
return a
}
q :: proc(a: i32, b: i32 = 7) -> i32 {
return a
}
mix :: proc{p, q}
main :: proc() {
a := mix("s", "s")
_ = a
}
