---
trigger: always_on
---
<!-- GENERATED from AGENTS.md. Deploy to .agent/rules/icsds.md when a project scaffold is requested. -->

## ICSDS project rules
- Read AGENTS.md first. It is the canonical instruction source.
- Model tiers: delivery by default, architect for planning and security review, micro for trivial edits. The operator chooses the model.
- A context envelope must validate against context/handoff.schema.json before it is presented as done.
- Hard stops: production systems, credentials, customer data, destructive operations. Ask a human.
