package main
pair :: proc "contextless" () -> (int, ^int) {return 1, nil}
f :: proc "contextless" (status: ^int) {
    for {
        status or_break
        (status) or_continue
        value := pair() or_break
        _ = value
        (pair()) or_continue
    }
}
main :: proc() {f(nil)}
