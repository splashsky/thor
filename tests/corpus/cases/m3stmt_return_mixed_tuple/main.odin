package p

pair :: proc() -> (int, int) {return 1, 2}
first :: proc(x: int) -> (int, int, int) {return x, pair()}
last :: proc(x: int) -> (int, int, int) {return (pair()), x}
too_many :: proc(x: int) -> (int, int) {return x, pair()}
too_few :: proc(x: int) -> (int, int, int, int) {return (pair()), x}
no_results :: proc(x: int) {return (pair()), x}

main :: proc() {}
