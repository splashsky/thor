package p

E :: enum i8 { Neg = -1, Zero = 0, Pos = 1 }
#assert(E.Neg < .Zero)
#assert(.Zero > E.Neg)
#assert(E.Pos >= .Zero)
#assert(.Zero <= E.Pos)
#assert(E.Pos != .Neg)
#assert(E.Zero == .Zero)
#assert(E.Neg != E.Pos)
f :: proc(value: E, condition: bool) {
	_ = value == .Neg
	_ = .Pos > value
	_ = .Neg if condition else value
	_ = value if condition else .Pos
	selected: E = .Neg if condition else .Pos
	_ = selected
}
