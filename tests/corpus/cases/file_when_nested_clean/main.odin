package main
when true {
	when false {
		A :: 1
	} else {
		A :: 2
	}
} else {
	A :: 3
}
main :: proc() {
	_ = A;
}
