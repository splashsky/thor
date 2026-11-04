package target

@(private="package")
next_feature :: proc "contextless" (features: string, position: ^int) -> string {
	for position^ < len(features) {
		start := position^
		for position^ < len(features) && features[position^] != ',' {
			if position^ < len(features) {position^ += 1}
		}
		end := position^
		position^ += 1
		if start != end {
			return features[start:end]
		}
	}
	return ""
}

@(private="package")
feature_list_contains :: proc "contextless" (features, name: string) -> bool {
	position := 0
	for {
		item := next_feature(features, &position)
		if item == "" {return false}
		if item == name {return true}
	}
}

@(require_results)
target_feature_valid_globally :: proc "contextless" (features: string) -> (ok: bool, invalid: string) {
	position := 0
	for {
		item := next_feature(features, &position)
		if item == "" {return true, ""}
		name := item
		if name[0] == '+' || name[0] == '-' {
			name = name[1:]
		}
		if name == "" || !feature_list_contains(GLOBAL_TARGET_FEATURES, name) {
			return false, item
		}
	}
}

@(require_results)
target_feature_enabled :: proc "contextless" (description: Description, features: string) -> bool {
	if !valid_description(description) {return false}
	position := 0
	for {
		item := next_feature(features, &position)
		if item == "" {return true}
		name := item
		want_enabled := true
		if name[0] == '+' || name[0] == '-' {
			want_enabled = name[0] == '+'
			name = name[1:]
		}
		if name == "" {return false}
		if feature_list_contains(WINDOWS_AMD64_DEFAULT_FEATURES, name) != want_enabled {
			return false
		}
	}
}
