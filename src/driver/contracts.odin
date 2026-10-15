package driver

import "../identity"
import "../target"

Request :: struct {
	metadata: identity.Metadata,
	target: target.Description,
	inputs: []string,
	output: string,
}
