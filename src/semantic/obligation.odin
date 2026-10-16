package semantic

import "../source"

// Checking obligations record what must be checked, in source order, with
// the context that decides when. The table order is the diagnostic order:
// checking processes obligations front to back, and that order never depends
// on roots, retention, or reference flags. An obligation with
// referenced=false still requires its check — use never gates checking, so
// an unused ordinary declaration keeps its static errors while losing
// nothing it never had, and an unused generic body waits for instantiation
// exactly like a used one would. Inactive branches stay recorded (syntax
// already ran) without receiving semantic checks. Provenance travels inline
// with each obligation so diagnostics, instantiation identity, and later
// retention explanations read one record.

Provenance :: struct {
	kind:   Provenance_Kind,
	span:   source.Span,
	symbol: Symbol_ID,
	detail: u32,
}

Obligation :: struct {
	kind:       Obligation_Kind,
	symbol:     Symbol_ID,
	provenance: Provenance,
	referenced: bool,
}

@(require_results)
artifact_obligation :: proc(artifact: Artifact, kind: Obligation_Kind, symbol: Symbol_ID, provenance: Provenance, referenced: bool) -> (Obligation_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if kind <= .Invalid || kind > .Foreign {
		return 0, .Invalid_Kind
	}
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) {
		return 0, .Invalid_Symbol
	}
	if provenance.kind <= .Invalid || provenance.kind > .Configuration {
		return 0, .Invalid_Kind
	}
	if provenance.symbol != 0 && u64(provenance.symbol) > u64(len(data.symbols)) {
		return 0, .Invalid_Symbol
	}
	if u64(len(data.obligations)) >= u64(max(u32)) {
		return 0, .Too_Large
	}
	if reserve(&data.obligations, len(data.obligations) + 1) != nil {
		return 0, .Allocation_Failed
	}
	append(&data.obligations, Obligation{kind, symbol, provenance, referenced})
	return Obligation_ID(len(data.obligations)), .None
}

@(require_results)
obligation_info :: proc "contextless" (artifact: Artifact, id: Obligation_ID) -> (Obligation, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return {}, data_error
	}
	if id == 0 || u64(id) > u64(len(data.obligations)) {
		return {}, .Invalid_Obligation
	}
	return data.obligations[int(id) - 1], .None
}

@(private="package", require_results)
validate_obligations :: proc "contextless" (data: ^Artifact_Data) -> Error {
	if u64(len(data.obligations)) > u64(max(u32)) {
		return .Too_Large
	}
	for obligation in data.obligations {
		if obligation.kind <= .Invalid || obligation.kind > .Foreign {
			return .Invalid_Kind
		}
		if obligation.symbol == 0 || u64(obligation.symbol) > u64(len(data.symbols)) {
			return .Dangling_Reference
		}
		if obligation.provenance.kind <= .Invalid || obligation.provenance.kind > .Configuration {
			return .Invalid_Kind
		}
		if obligation.provenance.symbol != 0 && u64(obligation.provenance.symbol) > u64(len(data.symbols)) {
			return .Dangling_Reference
		}
	}
	return .None
}
