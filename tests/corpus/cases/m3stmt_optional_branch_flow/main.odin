package p

deferred :: proc() -> int {
	for {defer (1 == 1) or_break missing}
}

blank :: proc() -> int {
	for {(1 == 1) or_break _}
}

nested :: proc() -> int {
	outer: for {for {(1 == 1) or_break missing}}
}

blank_label :: proc() -> int {
	_: for {for {(1 == 1) or_break}}
}

continued :: proc() -> int {
	for {defer (1 == 1) or_continue missing}
}
