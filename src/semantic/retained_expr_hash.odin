package semantic

@(private="package")
retained_hash_bytes :: proc "contextless" (bytes, kind: string) -> (u64, bool) {
	switch kind {
	case "fnv32", "fnv32a":
		hash: u32 = 2166136261
		for i in 0..<len(bytes) {
			byte := bytes[i]
			if kind == "fnv32a" {hash = (hash ~ u32(byte)) * 16777619}
			else {hash = (hash * 16777619) ~ u32(byte)}
		}
		return u64(hash), true
	case "fnv64", "fnv64a":
		hash: u64 = 14695981039346656037
		for i in 0..<len(bytes) {
			byte := bytes[i]
			if kind == "fnv64a" {hash = (hash ~ u64(byte)) * 1099511628211}
			else {hash = (hash * 1099511628211) ~ u64(byte)}
		}
		return hash, true
	case "adler32":
		a: u32 = 1
		b: u32
		for i in 0..<len(bytes) {
			byte := bytes[i]
			a = (a + u32(byte)) % 65521
			b = (b + a) % 65521
		}
		return u64((b << 16) | a), true
	case "crc32":
		crc: u32 = 0xffffffff
		for i in 0..<len(bytes) {
			byte := bytes[i]
			crc ~= u32(byte)
			for _ in 0..<8 {
				if crc & 1 != 0 {crc = (crc >> 1) ~ 0xedb88320}
				else {crc >>= 1}
			}
		}
		return u64(~crc), true
	}
	return 0, false
}
