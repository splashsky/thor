package main
p :: proc(a: [4]i32) -> i32 {
return a[0]
}
q :: proc(a: string) -> string {
return a
}
mix :: proc{p, q}
main :: proc() {
mix(1, 2, 3)
}
