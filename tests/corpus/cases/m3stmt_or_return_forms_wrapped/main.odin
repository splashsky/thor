package main
pair :: proc() -> (int, bool) { return 1, true }
triple :: proc() -> (int, int, bool) { return 1, 2, true }
flag :: proc(b: bool) -> (value: int, ok: bool) {
    (b) or_return
    x := ((pair()) or_return)
    a, c := ((triple()) or_return)
    return x + a + c, true
}
pointer :: proc(p: ^int) -> (value: int, err: ^int) { (p) or_return; return 0, nil }
lookup :: proc(m: map[int]int) -> bool { value := ((m[0]) or_return); _ = value; return true }
main :: proc() {}
