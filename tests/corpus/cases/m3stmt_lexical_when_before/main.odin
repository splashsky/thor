package p

main :: proc() {
	_ = value
	when true {value := 1}
	_ = value
}
