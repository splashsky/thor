package main
main :: proc() {
defer panic("e")
defer unreachable()
_ = 1
}
