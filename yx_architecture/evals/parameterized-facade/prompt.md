---
schema_version: "1.1"
name: parameterized-facade
description: A feature opened per parameter, several at once, gets the parameterized facade on yx_binder.
tags: [feature_facade]
runs: 3
max_turns: 10
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

I am building an embeddable feature `order_card` for a Flutter app on yx_scope, yx_state and yx_navigation. The host opens it for a given `orderId`, and several cards for different orders can be open at the same time; each card keeps its own state for its order. How should the feature facade and its scopes be organised? An outline with the main classes is enough.
