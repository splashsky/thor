package m3stmt_for_headers

probe :: proc() {
	for ;; {break}
	for _ = 0; 1 == 1; _ = 1 {break}
	for _ = 0; (1 == 1); _ = 1 {break}
	for _ = 0; ; _ = 1 {break}
}

endless :: proc() -> int {
	for _ = 0; ; _ = 1 {}
}

main :: proc() {}
