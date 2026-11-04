package main
main :: proc() {
	n: i8 = 8
	n /= 0
	n %= 0
	n %%= 0
	_ = n
}
