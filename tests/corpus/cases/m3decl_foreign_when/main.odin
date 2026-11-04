package main

foreign {
	before: int
	when true {
		chosen: int
		when (true) {
			nested :: proc() ---
		}
	} else {
		inactive: int
	}
	after: int
}

@(private="file") foreign {
	when (true) {
		local: int
	}
}

main :: proc() {}
