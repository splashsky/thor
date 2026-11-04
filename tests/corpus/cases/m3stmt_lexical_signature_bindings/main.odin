package m3stmt_lexical_signature_bindings

identity :: proc(arg: int) -> (result: int) {
	result = arg
	return
}

wrapped :: proc(arg: int) -> (result: int) {
	result = (arg)
	return
}

main :: proc() {
	_ = identity(1)
	_ = wrapped(2)
}
