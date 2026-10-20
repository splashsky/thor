package main
mix_a :: proc(a: i32) -> i32 {
return a
}
mix_b :: proc(a: string) -> string {
return a
}
mix :: proc{mix_a, mix_b}
take_string :: proc(x: string) {
}
main :: proc() {
a := mix(3)
take_string(a)
}
