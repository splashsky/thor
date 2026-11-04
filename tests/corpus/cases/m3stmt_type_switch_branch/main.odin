package p

f :: proc(x: any) {
	outer: for {
		switch v in x {
		case nil:
			_ = v
			continue outer
		case:
			_ = v
			break outer
		}
	}
}

main :: proc() {}
