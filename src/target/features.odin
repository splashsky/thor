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

@(private="package")
feature_profile :: proc "contextless" (base: Description) -> (names, defaults: string, known: bool) {
	switch base {
	case windows_amd64(): return WINDOWS_AMD64_TARGET_FEATURES, WINDOWS_AMD64_DEFAULT_FEATURES, true
	case linux_arm64(): return LINUX_ARM64_TARGET_FEATURES, LINUX_ARM64_DEFAULT_FEATURES, true
	case js_wasm32(): return JS_WASM32_TARGET_FEATURES, JS_WASM32_DEFAULT_FEATURES, true
	case freestanding_amd64_win64(): return FREESTANDING_AMD64_WIN64_TARGET_FEATURES, FREESTANDING_AMD64_WIN64_DEFAULT_FEATURES, true
	}
	return "", "", false
}

@(private="package")
feature_overrides_valid :: proc "contextless" (features, names: string) -> bool {
	position := 0
	for {
		item := next_feature(features, &position)
		if item == "" {return true}
		name := item
		if name[0] == '+' || name[0] == '-' {name = name[1:]}
		if name == "" || !feature_list_contains(names, name) {return false}
	}
}

@(private="package")
feature_defaults_valid :: proc "contextless" (features, names: string) -> bool {
	position := 0
	for {
		item := next_feature(features, &position)
		if item == "" {return true}
		if item[0] == '+' || item[0] == '-' || !feature_list_contains(names, item) {return false}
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
	enabled, _ := target_feature_enabled_detail(description, features)
	return enabled
}

@(require_results)
target_feature_valid_for_target :: proc "contextless" (description: Description, features: string) -> (ok: bool, invalid: string) {
	if !valid_description(description) {return false, ""}
	base := description
	base.feature_overrides = ""
	base.feature_defaults_known, base.feature_defaults = false, ""
	names, _, _ := feature_profile(base)
	position := 0
	for {
		item := next_feature(features, &position)
		if item == "" {return true, ""}
		name := item
		if name[0] == '+' || name[0] == '-' {name = name[1:]}
		if name == "" || !feature_list_contains(names, name) {return false, item}
	}
}

@(require_results)
target_feature_contains_all :: proc "contextless" (superset, features: string) -> (ok: bool, missing: string) {
	position := 0
	for {
		item := next_feature(features, &position)
		if item == "" {return true, ""}
		if !feature_list_contains(superset, item) {return false, item}
	}
}

@(require_results)
target_feature_enabled_detail :: proc "contextless" (description: Description, features: string) -> (ok: bool, missing: string) {
	if !valid_description(description) {return false, ""}
	base := description
	base.feature_overrides = ""
	base.feature_defaults_known, base.feature_defaults = false, ""
	_, defaults, _ := feature_profile(base)
	if description.feature_defaults_known {defaults = description.feature_defaults}
	position := 0
	for {
		item := next_feature(features, &position)
		if item == "" {return true, ""}
		name := item
		want_enabled := true
		if name[0] == '+' || name[0] == '-' {
			want_enabled = name[0] == '+'
			name = name[1:]
		}
		if name == "" {return false, item}
		enabled := feature_list_contains(defaults, name)
		override_position := 0
		for {
			override := next_feature(description.feature_overrides, &override_position)
			if override == "" {break}
			override_name := override
			override_enabled := true
			if override_name[0] == '+' || override_name[0] == '-' {
				override_enabled = override_name[0] == '+'
				override_name = override_name[1:]
			}
			if override_name == name {enabled = override_enabled}
		}
		if enabled != want_enabled {
			return false, item
		}
	}
}
