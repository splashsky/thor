package test
main :: proc() {
    x := 1
    _ = #config(FEATURE, x)
    _ = #config(FEATURE, (x))
}
