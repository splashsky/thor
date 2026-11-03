package semantic

@(private="package", require_results)
retained_integer_zero_policy :: proc(options: Check_Options) -> (Exact_Zero_Policy, Error) {
	switch options.integer_division_by_zero {
	case .Unspecified, .Trap: return .Trap, .None
	case .Zero: return .Zero, .None
	case .Self: return .Self, .None
	case .All_Bits: return .All_Bits, .None
	}
	return .Trap, .Invalid_Kind
}
