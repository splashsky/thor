package main
mix_a :: proc(a: i32) -> i32 {
return a
}
main :: proc() {
a := mix_a(3)
b := a + "s"
_ = b
}
