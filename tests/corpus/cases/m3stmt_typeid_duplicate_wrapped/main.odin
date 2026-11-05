package p

Alias :: (int)
f :: proc "contextless" (v: typeid) {
	switch (v) {
	case (int):
	case (Alias):
	}
}
