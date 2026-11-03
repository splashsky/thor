package universe_case

main :: proc() {
	a: byte = 3
	b: u8 = a
	_ = b
	_ = len("abc")
	p: ^int = nil
	if true && !false {
		_ = p
	}
}
