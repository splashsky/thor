package p

pair :: proc() -> (int, int) {return 1, 2}
first :: proc() -> (any, any) {return pair()}
second :: proc() -> (any, int) {return (pair())}
main :: proc() {}
