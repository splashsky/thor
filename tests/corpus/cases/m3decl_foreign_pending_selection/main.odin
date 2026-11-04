package p

foreign {
	a: int
	when true {
		b: int
		when false {
			unused: int
		} else {
			nested: int
		}
	}
}
foreign {}
when true {
	foreign {
		c: int
	}
} else {
	foreign {
		inactive: int
	}
}
