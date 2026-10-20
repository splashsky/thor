package main
a :: proc(a: i32) -> i32 {
return a
}
longer_name :: proc(a: i64, b: i64) {
}
mix :: proc{a, longer_name}
main :: proc() {
mix(1, 2, 3)
}
