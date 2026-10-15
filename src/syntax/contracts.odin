package syntax

import "../source"

Node_ID :: distinct u32

Node_Ref :: struct {
	id: Node_ID,
	span: source.Span,
}
