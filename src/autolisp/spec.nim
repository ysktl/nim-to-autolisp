## The JSON drawing spec: the entry point an AI agent writes instead of Nim.
## `parseSpec` → `validateSpec` (every problem, as `Diagnostic`s) →
## `buildSpec` (a `Program`). `specSchema` is the JSON Schema to hand the agent.

import ./spec/[model, validate, build, schema]
export model, validate, build, schema
