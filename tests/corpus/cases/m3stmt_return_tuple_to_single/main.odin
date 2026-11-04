package p

pair :: proc() -> (int, int) {return 1, 2}
check :: proc() -> int {return (pair())}
main :: proc() {}
