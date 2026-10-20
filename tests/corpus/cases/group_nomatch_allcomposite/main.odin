package main
p :: proc(a: [4]i32) -> i32 {
return a[0]
}
q :: proc(a: [2]string) -> string {
return a[0]
}
mix :: proc{p, q}
main :: proc() {
mix(1, 2, 3)
}
