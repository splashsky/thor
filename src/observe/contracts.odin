package observe

Event :: struct {
	sequence: u64,
	category: string,
	name: string,
	elapsed_nanoseconds: u64,
}
