package main

opt :: proc() -> (int, bool) {return 1, true}
bad_return :: proc() -> bool {return opt()  or_return}

main :: proc() {
	outer: for {
		value: bool = opt()  or_continue outer
		_ = value
		break
	}
}
