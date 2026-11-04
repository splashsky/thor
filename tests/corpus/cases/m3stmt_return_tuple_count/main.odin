package p

pair :: proc() -> (int, int) {return 1, 2}
triple :: proc() -> (int, int, int) {return 1, 2, 3}

too_few :: proc() -> (int, int, int) {return (pair())}
too_many :: proc() -> (int, int) {return triple()}

main :: proc() {}
