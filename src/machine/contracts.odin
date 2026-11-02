package machine

Section_ID :: distinct u32
Symbol_ID :: distinct u32

Fixup_Kind :: enum {
	Invalid,
	PC_Relative_32,
}

Fixup :: struct {
	section: Section_ID,
	offset: u64,
	symbol: Symbol_ID,
	addend: i64,
	kind: Fixup_Kind,
}
