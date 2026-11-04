package test

main :: proc() {
    x := 3
    _ = size_of(&x)
    _ = size_of((&x))
    _ = align_of(&x)
}
