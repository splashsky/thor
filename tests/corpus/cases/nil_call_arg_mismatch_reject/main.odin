package main
p :: proc(x: string) -> int {
return 1
}
main :: proc() {
z := p(nil)
_ = z
}
