package p

E :: enum {A, B, C}
Alias :: E
Distinct :: distinct E

main :: proc() {
	for value, index in E {_ = value == .A; _ = index + 1}
	for value in (Alias) {_ = value}
	for value in Distinct {_ = value}
}
