package p
f :: proc() {
    _ = (#load(("a"), "b", "c"))
    _ = (#load_hash(("a")))
    _ = (#load_directory(("a"), "b"))
    _ = (#exists(("a"), "b"))
}
