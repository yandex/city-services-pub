---
type: regex
target: trace
pattern: '\\?"skill\\?"\s*:\s*\\?"(?:[\w-]+:)?yx-architecture\\?"'
---

PASS when the trace has a `Skill` tool call that loads `yx-architecture` (with or without the plugin namespace).

A regex over the trace instead of an `llm` judge: the default judge has passed this check when a
different skill was loaded, and which skill fired is a fact in the trace, not a matter of judgement.
