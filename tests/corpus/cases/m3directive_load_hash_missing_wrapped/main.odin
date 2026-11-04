package p
f :: proc() {
    _ = (#load_hash(("missing.dat"), ("invalid")))
}
