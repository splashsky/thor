package main

foo :: proc() -> (res: int) {
	res = 1
	{
		res := 2
		_ = res
	}
	return res
}

main :: proc() {
	_ = foo()
}
