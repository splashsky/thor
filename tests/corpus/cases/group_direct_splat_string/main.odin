package main
p :: proc(a: [4]i32) -> i32 {
return a[0]
}
main :: proc() {
p("s")
}
