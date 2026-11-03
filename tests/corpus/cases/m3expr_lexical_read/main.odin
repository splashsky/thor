package p

read_local :: proc "contextless" (value: int) -> int {
	local := value
	return local
}
