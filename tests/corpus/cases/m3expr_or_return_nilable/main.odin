package main
pair :: proc "contextless" () -> (int, ^int) {return 1, nil}
single :: proc "contextless" (status: ^int) -> ^int {
    status or_return
    (status) or_return
    return status
}
multiple :: proc "contextless" () -> (value: int, status: ^int) {
    value = pair() or_return
    return
}
main :: proc() {_, _ = multiple(); _ = single(nil)}
