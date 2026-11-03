package p

E :: enum { A }
finish :: proc() {}
@(deferred_none = finish)
get :: proc() -> E { return .A }
f :: proc(condition: bool) {
	_ = .A if condition else get()
}
