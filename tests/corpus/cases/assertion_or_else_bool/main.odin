package main
main :: proc() {
ok := false
_ = ok
ok or_else panic("e")
}
