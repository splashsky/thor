package main
fail :: proc() -> int {
unreachable()
}
main :: proc() {
_ = fail()
}
