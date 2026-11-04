package main
f :: proc "contextless" (status: bool) -> int {
    status or_return
    (status) or_return
    return 0
}
main :: proc() {_ = f(true)}
