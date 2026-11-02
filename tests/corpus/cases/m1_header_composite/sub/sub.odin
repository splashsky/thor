package sub
evaluate :: proc(flags: int) {
	switch flags & {.Read, .Write} {}
}
