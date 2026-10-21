package main
main :: proc() {
ok := false
_ = ok
defer ok or_else panic("e")
}
