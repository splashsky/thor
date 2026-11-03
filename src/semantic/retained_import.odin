package semantic

import "../source"

@(private="package")
Retained_Import :: struct {
	symbol: Symbol_ID,
	target: Scope_ID,
}

@(require_results)
collect_retained_import :: proc(checker: Retained_Checker, file_scope, target_scope: Scope_ID, name: string, span: source.Span) -> (Symbol_ID, Error) {
	if checker == nil {return 0, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	if file_scope == 0 || u64(file_scope) > u64(len(artifact.scopes)) ||
	   target_scope == 0 || u64(target_scope) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(file_scope) - 1].kind != .File ||
	   artifact.scopes[int(target_scope) - 1].kind != .Package {
		return 0, .Invalid_Scope
	}
	if name == "" || span.file == 0 || span.end < span.start {return 0, .Invalid_Value}
	if u64(len(data.imports)) >= u64(max(u32)) {return 0, .Too_Large}
	if reserve(&data.imports, len(data.imports) + 1) != nil {return 0, .Allocation_Failed}
	symbol, symbol_error := artifact_symbol(data.artifact, name, file_scope, .Import_Name, 0, false, span)
	if symbol_error != .None {return 0, symbol_error}
	append(&data.imports, Retained_Import{symbol, target_scope})
	return symbol, .None
}

@(require_results)
retained_import_target :: proc "contextless" (checker: Retained_Checker, symbol: Symbol_ID) -> (Scope_ID, Error) {
	if checker == nil {return 0, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) ||
	   artifact.symbols[int(symbol) - 1].kind != .Import_Name {
		return 0, .Invalid_Symbol
	}
	for imported in data.imports {
		if imported.symbol == symbol {return imported.target, .None}
	}
	return 0, .Unresolved
}
