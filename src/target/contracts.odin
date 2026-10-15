package target

Byte_Order :: enum {
	Little,
	Big,
}

Description :: struct {
	architecture: string,
	operating_system: string,
	abi: string,
	object_format: string,
	pointer_bits: u16,
	byte_order: Byte_Order,
}
