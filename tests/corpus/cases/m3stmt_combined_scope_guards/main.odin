package m3stmt_combined_scope_guards

when (ODIN_OS) == (.Windows) {
	selected :: 1
} else {
	selected :: 2
}

main :: proc() {_ = selected}
