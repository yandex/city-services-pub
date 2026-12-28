---
type: llm
focus: last_message
---

PASS when the answer uses the parameterized facade on `yx_binder`: a long-lived feature scope that holds a `YxAutoBinder` keyed by the order id (and the widget factory), a screen scope per order built as a `DataScopeContainer` over the id with a `BaseDataScopeHolder` over a screen scope interface, and screen scopes that the binder creates and drops through `YxAutoBinderBuilder` in the widget factory. The contracts towards the host - `InputDeps`, `OutputDeps`, `WidgetFactory` - stay as in the simple case.

FAIL when the screen scopes are created and dropped by hand from navigation or kept in a map of holders inside the Feature, when a single `ScopeHolder` keeps all orders in one state, or when the answer relies on `yx_binder` types or methods that do not exist.
