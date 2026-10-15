package machine

Section_ID :: distinct u32
Symbol_ID :: distinct u32

Fixup :: struct {
	section: Section_ID,
	offset: u64,
	symbol: Symbol_ID,
	addend: i64,
}
