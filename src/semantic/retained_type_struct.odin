package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:mem"

// The reference accepts custom alignments only while the value fits one 28-bit digit.
@(private="package")
RETAINED_CUSTOM_ALIGN_LIMIT :: u64(1 << 27)

@(private="package", require_results)
retained_struct_type :: proc(artifact: Artifact, members: Scope_ID, packed := false, raw_union := false, alignment: u64 = 0, description := target.Description{}, all_or_none := false, simple := false, minimum: u64 = 0, maximum: u64 = 0) -> (Type_ID, Error) {
	if packed && (alignment != 0 || minimum != 0 || maximum != 0) || raw_union && all_or_none ||
	   alignment > RETAINED_CUSTOM_ALIGN_LIMIT || minimum > RETAINED_CUSTOM_ALIGN_LIMIT || maximum > RETAINED_CUSTOM_ALIGN_LIMIT ||
	   alignment != 0 && alignment & (alignment - 1) != 0 ||
	   minimum != 0 && minimum & (minimum - 1) != 0 || maximum != 0 && maximum & (maximum - 1) != 0 ||
	   minimum != 0 && maximum != 0 && minimum > maximum {
		return 0, .Invalid_Value
	}
	data, data_error := artifact_writable(artifact)
	if data_error != .None {return 0, data_error}
	if members == 0 || u64(members) > u64(len(data.scopes)) {return 0, .Invalid_Scope}
	if (alignment != 0 || minimum != 0 || maximum != 0) && data.retained_layout_bound && data.retained_layout != description.layout {
		return 0, .Invalid_Kind
	}
	if simple {
		for symbol in data.symbols {
			if symbol.scope != members {continue}
			if symbol.kind != .Variable || !retained_nearly_simple_type(data, symbol.type, 0) {return 0, .Invalid_Kind}
		}
	}
	id, error := artifact_struct(artifact, members)
	if error != .None {return 0, error}
	data.types[int(id) - 1].retained_struct = true
	data.types[int(id) - 1].retained_struct_packed = packed
	data.types[int(id) - 1].retained_struct_raw_union = raw_union
	data.types[int(id) - 1].retained_struct_all_or_none = all_or_none
	data.types[int(id) - 1].retained_struct_simple = simple
	alignment_error := retained_field_alignment_set(artifact, id, minimum, maximum)
	if alignment_error != .None {return 0, alignment_error}
	if alignment != 0 || minimum != 0 || maximum != 0 {
		_, natural_alignment, extent_error := retained_type_extent(artifact, id, description)
		if extent_error != .None {return 0, extent_error}
		data.retained_layout, data.retained_layout_bound = description.layout, true
		data.types[int(id) - 1].retained_struct_align = alignment
		data.types[int(id) - 1].retained_struct_natural_align = natural_alignment
	}
	return id, .None
}

@(private="package", require_results)
retained_struct_finish :: proc(input: Retained_Check_Input, node: syntax.Node_ID, members: Scope_ID, tags: Retained_Struct_Tags, report: ^Uncovered_Report) -> (Type_ID, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	if artifact.retained_layout_bound && artifact.retained_layout != input.description.layout {return 0, .Invalid_Kind}
	names_error := retained_struct_using_names(data.artifact, members, input.scratch)
	if names_error == .Invalid_Kind {
		uncovered := input
		uncovered.node = node
		return 0, retained_uncovered_node(uncovered, report)
	}
	if names_error != .None {return 0, names_error}
	id, error := retained_struct_type(data.artifact, members, tags.packed, tags.raw_union, tags.alignment, input.description, tags.all_or_none, tags.simple, tags.minimum, tags.maximum)
	if error == .Invalid_Kind || error == .Invalid_Type || error == .Invalid_Value ||
	   error == .Dangling_Reference || error == .Overflow {
		uncovered := input
		uncovered.node = node
		return 0, retained_uncovered_node(uncovered, report)
	}
	return id, error
}

@(private="package", require_results)
retained_nearly_simple_type :: proc "contextless" (data: ^Artifact_Data, id: Type_ID, depth: int) -> bool {
	if depth > 64 {return false}
	canonical, valid := canonical_id(data, id)
	if !valid {return false}
	info := data.types[int(canonical) - 1]
	#partial switch info.kind {
	case .Basic:
		if info.basic.untyped != .Invalid {return false}
		kind := info.basic.typed
		return kind >= .Bool && kind <= .Rawptr || kind == .Typeid || kind >= .I16le && kind <= .F64be
	case .Boolean, .Integer, .Float, .Raw_Pointer, .Typeid, .Pointer, .Multi_Pointer, .SOA_Pointer, .Proc, .Bit_Set:
		return true
	case .Enum:
		if !info.retained_enum || !info.enum_complete {return false}
		return retained_nearly_simple_type(data, info.elem_a, depth + 1)
	case .Distinct, .Bit_Field, .Array, .Enumerated_Array, .SIMD, .Matrix:
		return retained_nearly_simple_type(data, info.elem_a, depth + 1)
	case .Struct:
		if !info.retained_struct {return false}
		if info.retained_struct_simple {return true}
		for symbol in data.symbols {
			if symbol.scope != info.members {continue}
			if symbol.kind != .Variable || !retained_nearly_simple_type(data, symbol.type, depth + 1) {return false}
		}
		return true
	case .Union:
		if !info.retained_union || count_variants(data, info.members) != 1 {return false}
		for symbol in data.symbols {
			if symbol.scope == info.members && symbol.kind == .Variable {
				return retained_nearly_simple_type(data, symbol.type, depth + 1)
			}
		}
		return false
	case:
		return false
	}
}

@(private="package", require_results)
retained_struct_members_equal :: proc "contextless" (data: ^Artifact_Data, a_id, b_id: Type_ID, a, b: Type_Info, shape: bool) -> bool {
	if !a.retained_struct || !b.retained_struct ||
	   a.retained_struct_packed != b.retained_struct_packed ||
	   a.retained_struct_raw_union != b.retained_struct_raw_union ||
	   a.retained_struct_all_or_none != b.retained_struct_all_or_none ||
	   a.retained_soa != b.retained_soa {return false}
	if a.retained_soa {
		if a.retained_soa_slice != b.retained_soa_slice ||
		   a.retained_soa_dynamic != b.retained_soa_dynamic || a.count != b.count {return false}
		if shape {
			if !shape_equal(data, a.elem_a, b.elem_a) {return false}
		} else if !operands_equal(data, a.elem_a, b.elem_a) {
			return false
		}
	}
	if a.retained_struct_align != b.retained_struct_align {
		if !data.retained_layout_bound {return false}
		description := target.Description{layout = data.retained_layout}
		_, a_alignment, a_error := retained_layout_extent(data, a_id, description, 0)
		_, b_alignment, b_error := retained_layout_extent(data, b_id, description, 0)
		if a_error != .None || b_error != .None {return false}
		if a_alignment != b_alignment {return false}
	}
	_, a_policy := find_policy(data, a_id)
	_, b_policy := find_policy(data, b_id)
	if a_policy || b_policy {return false}
	ai, bi := 0, 0
	for {
		for ai < len(data.symbols) && data.symbols[ai].scope != a.members {ai += 1}
		for bi < len(data.symbols) && data.symbols[bi].scope != b.members {bi += 1}
		if ai == len(data.symbols) || bi == len(data.symbols) {
			return ai == len(data.symbols) && bi == len(data.symbols)
		}
		left, right := data.symbols[ai], data.symbols[bi]
		if left.kind != .Variable || right.kind != .Variable ||
		   member_name(data, left) != member_name(data, right) {
			return false
		}
		left_using := retained_field_using_target(data, a.members, Symbol_ID(ai + 1)) != 0
		right_using := retained_field_using_target(data, b.members, Symbol_ID(bi + 1)) != 0
		if left_using != right_using ||
		   retained_field_subtype(data, Symbol_ID(ai + 1)) != retained_field_subtype(data, Symbol_ID(bi + 1)) {return false}
		if retained_field_tag_text(data, Symbol_ID(ai + 1)) != retained_field_tag_text(data, Symbol_ID(bi + 1)) {return false}
		if shape {
			if !shape_equal(data, left.type, right.type) {return false}
		} else if !operands_equal(data, left.type, right.type) {
			return false
		}
		ai += 1
		bi += 1
	}
}

@(private="package", require_results)
retained_struct_raw_extent :: proc "contextless" (data: ^Artifact_Data, info: Type_Info, description: target.Description, depth: int) -> (u64, u64, Error) {
	size, alignment := u64(0), u64(1)
	for symbol in data.symbols {
		if symbol.scope != info.members || symbol.kind != .Variable {continue}
		field_size, field_align, error := extent_rec(data, symbol.type, description, depth)
		if error != .None {return 0, 0, error}
		if field_size > size {size = field_size}
		if !info.retained_struct_packed && field_align > alignment {alignment = field_align}
	}
	if info.retained_struct_align != 0 {alignment = info.retained_struct_align}
	rounded, error := align_up(size, alignment)
	if error != .None {return 0, 0, error}
	return rounded, alignment, .None
}

@(private="package")
Retained_Struct_Tags :: struct {
	packed, raw_union, all_or_none, simple: bool,
	alignment, minimum, maximum: u64,
}

@(private="package", require_results)
retained_struct_tags :: proc(input: Retained_Check_Input, tags: syntax.Node_ID, report: ^Uncovered_Report) -> (Retained_Struct_Tags, Error) {
	result: Retained_Struct_Tags
	tag, tag_error := syntax.first_child(input.tree, tags)
	if tag_error != .None {return {}, .Invalid_Value}
	align_tag, min_tag, max_tag := syntax.Node_ID(0), syntax.Node_ID(0), syntax.Node_ID(0)
	for tag != 0 {
		spelling, has_argument, name_error := retained_aggregate_tag_name(input, tag)
		if name_error != .None {return {}, name_error}
		uncovered := input
		uncovered.node = tag
		switch spelling {
		case "packed":
			if result.packed || has_argument {return {}, retained_uncovered_node(uncovered, report)}
			result.packed = true
		case "raw_union":
			if result.raw_union || has_argument {return {}, retained_uncovered_node(uncovered, report)}
			result.raw_union = true
		case "all_or_none":
			if result.all_or_none || has_argument {return {}, retained_uncovered_node(uncovered, report)}
			result.all_or_none = true
		case "simple":
			if result.simple || has_argument {return {}, retained_uncovered_node(uncovered, report)}
			result.simple = true
		case "align":
			if align_tag != 0 || !has_argument {return {}, retained_uncovered_node(uncovered, report)}
			align_tag = tag
		case "min_field_align", "field_align":
			if min_tag != 0 || !has_argument {return {}, retained_uncovered_node(uncovered, report)}
			min_tag = tag
		case "max_field_align":
			if max_tag != 0 || !has_argument {return {}, retained_uncovered_node(uncovered, report)}
			max_tag = tag
		case:
			return {}, retained_uncovered_node(uncovered, report)
		}
		tag, tag_error = syntax.next_sibling(input.tree, tag)
		if tag_error != .None {return {}, .Invalid_Value}
	}
	if result.raw_union && result.all_or_none {
		uncovered := input
		uncovered.node = tags
		return {}, retained_uncovered_node(uncovered, report)
	}
	for item in ([?]struct {node: syntax.Node_ID, name: string}{
		{min_tag, "min_field_align"}, {max_tag, "max_field_align"}, {align_tag, "align"},
	}) {
		if item.node == 0 {continue}
		if result.packed {
			uncovered := input
			uncovered.node = item.node
			if input.diagnostics == nil {return {}, retained_uncovered_node(uncovered, report)}
			hash, hash_error := syntax.first_child(input.tree, item.node)
			name, name_error := syntax.next_sibling(input.tree, hash)
			argument, argument_error := syntax.next_sibling(input.tree, name)
			if hash_error != .None || name_error != .None || argument_error != .None || argument == 0 {
				return {}, .Invalid_Value
			}
			part, part_error := syntax.node(input.tree, argument)
			if part_error != .None {return {}, .Invalid_Value}
			message: [96]u8
			at := copy(message[:], "'#")
			at += copy(message[at:], item.name)
			at += copy(message[at:], "' cannot be applied with '#packed'")
			record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM068", severity = .Error, primary = part.span,
				message = string(message[:at]),
			})
			if record_error != .None {return {}, record_error}
		} else {
			value, align_error := retained_aggregate_alignment(input, item.node, report, item.name)
			if align_error != .None {return {}, align_error}
			switch item.name {
			case "min_field_align": result.minimum = value
			case "max_field_align": result.maximum = value
			case "align": result.alignment = value
			}
		}
	}
	if result.alignment != 0 && result.minimum != 0 && result.alignment < result.minimum {
		if error := retained_field_alignment_conflict(input, align_tag, "align", result.alignment, "less", "min_field_align", result.minimum, report); error != .None {return {}, error}
	}
	if result.alignment != 0 && result.maximum != 0 && result.alignment > result.maximum {
		if error := retained_field_alignment_conflict(input, align_tag, "align", result.alignment, "greater", "max_field_align", result.maximum, report); error != .None {return {}, error}
	}
	if result.minimum != 0 && result.maximum != 0 && result.minimum > result.maximum {
		if error := retained_field_alignment_conflict(input, align_tag, "min_field_align", result.minimum, "greater", "max_field_align", result.maximum, report); error != .None {return {}, error}
		result.minimum, result.maximum = result.maximum, result.minimum
	}
	return result, .None
}

@(private="package", require_results)
retained_field_alignment_conflict :: proc(input: Retained_Check_Input, align_tag: syntax.Node_ID, left: string, a: u64, relation, right: string, b: u64, report: ^Uncovered_Report) -> Error {
	if input.diagnostics == nil {
		uncovered := input
		uncovered.node = align_tag if align_tag != 0 else input.node
		return retained_uncovered_node(uncovered, report)
	}
	span: source.Span
	if align_tag != 0 {
		hash, hash_error := syntax.first_child(input.tree, align_tag)
		name, name_error := syntax.next_sibling(input.tree, hash)
		argument, argument_error := syntax.next_sibling(input.tree, name)
		if hash_error != .None || name_error != .None || argument_error != .None || argument == 0 {return .Invalid_Value}
		part, part_error := syntax.node(input.tree, argument)
		if part_error != .None {return .Invalid_Value}
		span = part.span
	}
	a_buffer, b_buffer: [32]u8
	a_text := render_u64(a, a_buffer[:])
	b_text := render_u64(b, b_buffer[:])
	message: [192]u8
	at := copy(message[:], "#")
	at += copy(message[at:], left)
	at += copy(message[at:], "(")
	at += copy(message[at:], a_text)
	at += copy(message[at:], ") is defined to be ")
	at += copy(message[at:], relation)
	at += copy(message[at:], " than #")
	at += copy(message[at:], right)
	at += copy(message[at:], "(")
	at += copy(message[at:], b_text)
	at += copy(message[at:], ")")
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM_FIELD_ALIGN_CONFLICT", severity = .Error, primary = span, message = string(message[:at]),
	})
}

@(private="package", require_results)
retained_aggregate_alignment :: proc(input: Retained_Check_Input, tag: syntax.Node_ID, report: ^Uncovered_Report, directive := "align") -> (u64, Error) {
	hash, hash_error := syntax.first_child(input.tree, tag)
	name, name_error := syntax.next_sibling(input.tree, hash)
	argument, argument_error := syntax.next_sibling(input.tree, name)
	if hash_error != .None || name_error != .None || argument_error != .None || argument == 0 {
		return 0, .Invalid_Value
	}
	extra, extra_error := syntax.next_sibling(input.tree, argument)
	if extra_error != .None || extra != 0 {return 0, .Invalid_Value}
	argument_input := input
	argument_input.node = argument
	argument_input.expected_type = 0
	operand, operand_error := check_retained_expression(argument_input, report)
	if operand_error != .None {return 0, operand_error}
	value, covered, value_error := retained_struct_alignment(input, operand)
	if value_error != .None {return 0, value_error}
	if !covered {
		if operand.mode == .Value || operand.mode == .Variable {
			if operand.type == 0 || input.diagnostics == nil {return 0, retained_uncovered_node(argument_input, report)}
			part, part_error := syntax.node(input.tree, argument)
			if part_error != .None {return 0, .Invalid_Value}
			message: [96]u8
			at := copy(message[:], "#")
			at += copy(message[at:], directive)
			at += copy(message[at:], " must be a constant")
			record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM074", severity = .Error, primary = part.span, message = string(message[:at]),
			})
			if record_error != .None {return 0, record_error}
			return 0, .None
		}
		data := (^Retained_Checker_Data)(input.checker)
		if operand.mode != .Constant || operand.type == 0 || operand.exact == 0 ||
		   u64(operand.exact) > u64(len(data.values)) {
			return 0, retained_uncovered_node(argument_input, report)
		}
		exact := data.values[int(operand.exact) - 1].value
		class, class_error := retained_value_class(data.artifact, operand.type)
		integer_type := class_error == .None && class == .Integer
		if class_error == .Invalid_Kind {
			path: [65]Type_ID
			if !retained_type_proven((^Artifact_Data)(data.artifact), operand.type, &path, 0) {
				return 0, retained_uncovered_node(argument_input, report)
			}
		} else if class_error != .None {
			return 0, class_error
		}
		basic, basic_error := retained_underlying_basic(data.artifact, operand.type)
		if basic_error == .None && basic.untyped != .Invalid {integer_type = true}
		if basic_error != .None && basic_error != .Invalid_Kind {return 0, basic_error}
		if !integer_type || exact.kind != .Integer {
			if input.diagnostics == nil {return 0, retained_uncovered_node(argument_input, report)}
			part, part_error := syntax.node(input.tree, argument)
			if part_error != .None {return 0, .Invalid_Value}
			message: [96]u8
			at := copy(message[:], "#")
			at += copy(message[at:], directive)
			at += copy(message[at:], " must be an integer")
			record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM074", severity = .Error, primary = part.span, message = string(message[:at]),
			})
			if record_error != .None {return 0, record_error}
			return 0, .None
		}
		text := exact.components[0].text
		raw, number_error := const_to_integer(text, true, 64, input.description, input.scratch)
		if number_error == .Invalid_Value {
			return 0, retained_uncovered_node(argument_input, report)
		}
		if number_error != .None && number_error != .Overflow {return 0, number_error}
		number := i64(raw)
		too_large := number_error == .Overflow || number <= -(1 << 28) || number >= (1 << 28)
		if !too_large && number > 0 && raw & (raw - 1) == 0 {
			return 0, retained_uncovered_node(argument_input, report)
		}
		if input.diagnostics == nil {return 0, retained_uncovered_node(argument_input, report)}
		part, part_error := syntax.node(input.tree, argument)
		if part_error != .None {return 0, .Invalid_Value}
		suffix := " too large, " if too_large else " must be a power of 2, got "
		code := "SEM075" if too_large else "SEM073"
		if len(text) > max(int) - len(directive) - len(suffix) - 1 {return 0, .Too_Large}
		message := make([]u8, 1 + len(directive) + len(suffix) + len(text), input.scratch)
		if message == nil {return 0, .Allocation_Failed}
		defer delete(message, input.scratch)
		at := copy(message, "#")
		at += copy(message[at:], directive)
		at += copy(message[at:], suffix)
		at += copy(message[at:], text)
		record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = code, severity = .Error, primary = part.span, message = string(message[:at]),
		})
		if record_error != .None {return 0, record_error}
		return 0, .None
	}
	return value, .None
}

@(private="package", require_results)
retained_struct_alignment :: proc(input: Retained_Check_Input, operand: Retained_Operand) -> (u64, bool, Error) {
	if input.checker == nil {return 0, false, .Invalid_Value}
	if operand.mode != .Constant || operand.type == 0 || operand.exact == 0 {return 0, false, .None}
	data := (^Retained_Checker_Data)(input.checker)
	if u64(operand.exact) > u64(len(data.values)) {return 0, false, .Invalid_Constant}
	if data.values[int(operand.exact) - 1].value.kind != .Integer {return 0, false, .None}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, false, artifact_error}
	current := operand.type
	for _ in 0..=len(artifact.types) {
		id, identity_error := type_identity(data.artifact, current)
		if identity_error != .None {return 0, false, identity_error}
		info := artifact.types[int(id) - 1]
		if info.kind == .Distinct {
			if info.elem_a == 0 {return 0, false, .None}
			current = info.elem_a
			continue
		}
		if info.kind == .Enum {return 0, false, .None}
		break
	}
	value, covered, error := retained_array_count(input, operand)
	if error != .None || !covered {return 0, covered, error}
	if value == 0 || value > RETAINED_CUSTOM_ALIGN_LIMIT || value & (value - 1) != 0 {return 0, false, .None}
	return value, true, .None
}

@(private="package", require_results)
retained_struct_field_type :: proc(input: Retained_Check_Input, field: syntax.Node_ID, report: ^Uncovered_Report) -> (syntax.Node_ID, Error) {
	_, type_node, _, _, error := retained_struct_field_parts(input, field, report)
	return type_node, error
}

@(private="package", require_results)
retained_struct_field_parts :: proc(input: Retained_Check_Input, field: syntax.Node_ID, report: ^Uncovered_Report) -> (syntax.Node_ID, syntax.Node_ID, bool, bool, Error) {
	node, error := syntax.node(input.tree, field)
	if error != .None {return 0, 0, false, false, .Invalid_Value}
	uncovered := input
	uncovered.node = field
	if node.kind != .Field_Declaration {return 0, 0, false, false, retained_uncovered_node(uncovered, report)}
	names, names_error := syntax.first_child(input.tree, field)
	if names_error != .None || names == 0 {return 0, 0, false, false, .Invalid_Value}
	names_node, names_node_error := syntax.node(input.tree, names)
	if names_node_error != .None {return 0, 0, false, false, .Invalid_Value}
	using_field, subtype := false, false
	if names_node.kind == .Operator {
		token, token_error := syntax.token(input.tree, names_node.tokens.start)
		if token_error != .None || token.kind != .Kw_Using || u64(names_node.tokens.end) != u64(names_node.tokens.start) + 1 {
			return 0, 0, false, false, .Invalid_Value
		}
		using_field = true
		names, names_error = syntax.next_sibling(input.tree, names)
		if names_error != .None || names == 0 {return 0, 0, false, false, .Invalid_Value}
		names_node, names_node_error = syntax.node(input.tree, names)
		if names_node_error != .None {return 0, 0, false, false, .Invalid_Value}
	}
	if names_node.kind == .Parameter_Prefix_List {
		view, view_error := source.view(input.snapshot)
		if view_error != .None {return 0, 0, false, false, .Invalid_Value}
		prefix, prefix_error := syntax.first_child(input.tree, names)
		if prefix_error != .None {return 0, 0, false, false, .Invalid_Value}
		for prefix != 0 {
			part, part_error := syntax.node(input.tree, prefix)
			if part_error != .None || part.kind != .Parameter_Prefix {return 0, 0, false, false, .Invalid_Value}
			token, token_error := syntax.token(input.tree, part.tokens.start)
			if token_error != .None {return 0, 0, false, false, .Invalid_Value}
			if token.kind == .Kw_Using {
				using_field = true
			} else {
				name_token, name_error := syntax.token(input.tree, part.tokens.start + 1)
				if token.kind != .Hash || name_error != .None || name_token.span.end > u64(len(view.text)) ||
				   name_token.span.end < name_token.span.start {return 0, 0, false, false, .Invalid_Value}
				if view.text[int(name_token.span.start):int(name_token.span.end)] != "subtype" {
					return 0, 0, false, false, retained_uncovered_node(uncovered, report)
				}
				subtype = true
			}
			prefix, prefix_error = syntax.next_sibling(input.tree, prefix)
			if prefix_error != .None {return 0, 0, false, false, .Invalid_Value}
		}
		names, names_error = syntax.next_sibling(input.tree, names)
		if names_error != .None || names == 0 {return 0, 0, false, false, .Invalid_Value}
		names_node, names_node_error = syntax.node(input.tree, names)
		if names_node_error != .None {return 0, 0, false, false, .Invalid_Value}
	}
	if names_node.kind != .Name_List {
		if !using_field && !subtype {return 0, 0, false, false, retained_uncovered_node(uncovered, report)}
		extra, extra_error := syntax.next_sibling(input.tree, names)
		if extra_error != .None {return 0, 0, false, false, .Invalid_Value}
		if extra != 0 {return 0, 0, false, false, retained_uncovered_node(uncovered, report)}
		return 0, names, using_field, subtype, .None
	}
	first_name, first_name_error := syntax.first_child(input.tree, names)
	if first_name_error != .None || first_name == 0 {return 0, 0, false, false, .Invalid_Value}
	if using_field {
		another, another_error := syntax.next_sibling(input.tree, first_name)
		if another_error != .None {return 0, 0, false, false, .Invalid_Value}
		if another != 0 {return 0, 0, false, false, retained_uncovered_node(uncovered, report)}
	}
	colon, colon_error := syntax.next_sibling(input.tree, names)
	if colon_error != .None || colon == 0 {return 0, 0, false, false, .Invalid_Value}
	colon_node, colon_node_error := syntax.node(input.tree, colon)
	type_node, type_error := syntax.next_sibling(input.tree, colon)
	if colon_node_error != .None || colon_node.kind != .Operator || type_error != .None || type_node == 0 {
		return 0, 0, false, false, .Invalid_Value
	}
	extra, extra_error := syntax.next_sibling(input.tree, type_node)
	if extra_error != .None {return 0, 0, false, false, .Invalid_Value}
	if extra != 0 {
		tag, tag_error := syntax.node(input.tree, extra)
		after_tag, after_error := syntax.next_sibling(input.tree, extra)
		if tag_error != .None || after_error != .None {return 0, 0, false, false, .Invalid_Value}
		if tag.kind != .Literal_Expression || after_tag != 0 {
			return 0, 0, false, false, retained_uncovered_node(uncovered, report)
		}
	}
	return names, type_node, using_field, subtype, .None
}

@(private="package", require_results)
retained_struct_add_field :: proc(input: Retained_Check_Input, field: syntax.Node_ID, members: Scope_ID, field_type: Type_ID, report: ^Uncovered_Report) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return artifact_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid_Value}
	names, type_node, using_field, subtype, parts_error := retained_struct_field_parts(input, field, report)
	if parts_error != .None {return parts_error}
	if subtype {
		base, _, base_error := retained_field_base(artifact, field_type)
		if base_error != .None {
			uncovered := input
			uncovered.node = field
			return retained_uncovered_node(uncovered, report)
		}
		info := artifact.types[int(base) - 1]
		if info.retained_soa {
			uncovered := input
			uncovered.node = field
			return retained_uncovered_node(uncovered, report)
		}
		allowed := info.kind == .Struct || info.kind == .Bit_Field || info.kind == .Array && info.count <= 4
		if !allowed {
			if using_field {
				uncovered := input
				uncovered.node = field
				return retained_uncovered_node(uncovered, report)
			}
			name := type_node
			if names != 0 {
				first, first_error := syntax.first_child(input.tree, names)
				if first_error != .None || first == 0 {return .Invalid_Value}
				name = first
			}
			name_node, name_error := syntax.node(input.tree, name)
			if name_error != .None {return .Invalid_Value}
			spelling := "_"
			if names != 0 {
				if name_node.kind != .Name {
					uncovered := input
					uncovered.node = name
					return retained_uncovered_node(uncovered, report)
				}
				if name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
					return .Invalid_Value
				}
				spelling = view.text[int(name_node.span.start):int(name_node.span.end)]
			}
			if input.diagnostics == nil {
				uncovered := input
				uncovered.node = field
				return retained_uncovered_node(uncovered, report)
			}
			path: [65]Type_ID
			if !retained_type_proven(artifact, field_type, &path, 0) {
				uncovered := input
				uncovered.node = field
				return retained_uncovered_node(uncovered, report)
			}
			arena: mem.Dynamic_Arena
			mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
			defer mem.dynamic_arena_destroy(&arena)
			type_name, rendered := render_deref_type(data.artifact, field_type, input.description, mem.dynamic_arena_allocator(&arena))
			if !rendered {
				uncovered := input
				uncovered.node = field
				return retained_uncovered_node(uncovered, report)
			}
			prefix, middle, suffix := "'subtype' cannot be applied to the field '", "' of type '", "'"
			message := make([]u8, len(prefix) + len(spelling) + len(middle) + len(type_name) + len(suffix), input.scratch)
			if message == nil {return .Allocation_Failed}
			defer delete(message, input.scratch)
			at := copy(message, prefix)
			at += copy(message[at:], spelling)
			at += copy(message[at:], middle)
			at += copy(message[at:], type_name)
			at += copy(message[at:], suffix)
			diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM074", severity = .Error, primary = name_node.span, message = string(message[:at]),
			})
			if diagnostic_error != .None {return diagnostic_error}
		}
	}
	if names == 0 {
		field_node, field_error := syntax.node(input.tree, field)
		if field_error != .None {return .Invalid_Value}
		symbol, symbol_error := artifact_symbol(data.artifact, "_", members, .Variable, field_type, false, field_node.span)
		if symbol_error != .None {return symbol_error}
		tag_error := retained_field_tag_set(data.artifact, symbol, "", subtype)
		if tag_error != .None {return tag_error}
		if !using_field {return .None}
		using_error := retained_struct_add_using(data.artifact, members, symbol, field_node.span)
		if using_error == .Invalid_Kind || using_error == .Invalid_Type {
			uncovered := input
			uncovered.node = field
			return retained_uncovered_node(uncovered, report)
		}
		return using_error
	}
	tag, tag_error := syntax.next_sibling(input.tree, type_node)
	if tag_error != .None {return .Invalid_Value}
	tag_bytes, tag_length, decode_error := retained_field_tag_decode(input, tag, report)
	if decode_error != .None {return decode_error}
	defer delete(tag_bytes, input.scratch)
	name, name_error := syntax.first_child(input.tree, names)
	if name_error != .None {return .Invalid_Value}
	for name != 0 {
		name_node, node_error := syntax.node(input.tree, name)
		if node_error != .None || name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
			return .Invalid_Value
		}
		if name_node.kind != .Name {
			uncovered := input
			uncovered.node = name
			return retained_uncovered_node(uncovered, report)
		}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		if len(spelling) == 0 {return .Invalid_Value}
		if !is_blank(spelling) {
			for previous in artifact.symbols {
				if previous.scope == members && member_name(artifact, previous) == spelling {
					uncovered := input
					uncovered.node = name
					return retained_uncovered_node(uncovered, report)
				}
			}
		}
		symbol, symbol_error := artifact_symbol(data.artifact, spelling, members, .Variable, field_type, false, name_node.span)
		if symbol_error != .None {return symbol_error}
		store_error := retained_field_tag_set(data.artifact, symbol, string(tag_bytes[:tag_length]), subtype)
		if store_error != .None {return store_error}
		if using_field {
			using_error := retained_struct_add_using(data.artifact, members, symbol, name_node.span)
			if using_error == .Invalid_Kind || using_error == .Invalid_Type {
				uncovered := input
				uncovered.node = field
				return retained_uncovered_node(uncovered, report)
			}
			if using_error != .None {return using_error}
		}
		name, name_error = syntax.next_sibling(input.tree, name)
		if name_error != .None {return .Invalid_Value}
	}
	return .None
}
