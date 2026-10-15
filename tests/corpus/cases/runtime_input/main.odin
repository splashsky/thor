package main
import "core:os"
main :: proc() {
	buffer: [32]u8
	for {
		count, err := os.read(os.stdin, buffer[:])
		if count > 0 { _, _ = os.write(os.stdout, buffer[:count]) }
		if err != nil || count == 0 { break }
	}
}
