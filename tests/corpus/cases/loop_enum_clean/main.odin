package main

E :: enum { A, B }

main :: proc() {
	for x in E {
		break
	}
}
