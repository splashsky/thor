package main

@cold when ODIN_OS == .Linux {
	f :: proc(x: int) -> int {
		return x + 1
	}
}

main :: proc() {
}
