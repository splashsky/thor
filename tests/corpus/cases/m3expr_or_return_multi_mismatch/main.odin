package main
named :: proc "contextless" (status: bool) -> (value: int, result: int) {
    status or_return
    return 0, 0
}
unnamed :: proc "contextless" (status: bool) -> (int, int) {
    (status) or_return
    return 0, 0
}
main :: proc() {_, _ = named(true); _, _ = unnamed(true)}
