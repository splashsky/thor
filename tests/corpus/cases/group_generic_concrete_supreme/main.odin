package main
c :: proc(a: string, b: string) -> string {
return a
}
g :: proc(a: $T, b: i32) -> T {
return a
}
mix :: proc{c, g}
main :: proc() {
a := mix("s", "s")
_ = a
}
