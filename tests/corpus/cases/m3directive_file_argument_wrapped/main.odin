package p
f :: proc(s: string) {
    _ = (#load((123)))
    _ = (#load_hash(("a"), (123)))
    _ = (#load_directory((s)))
    _ = (#exists((123)))
}
