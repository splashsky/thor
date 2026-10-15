package ir

import "../source"

Value_ID :: distinct u32
Block_ID :: distinct u32

Location :: struct {
	value: Value_ID,
	span: source.Span,
}
