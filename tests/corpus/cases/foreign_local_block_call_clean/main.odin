package main
main :: proc() {
	foreign {
		f :: proc() ---
	}
	f();
}
