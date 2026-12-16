# Warp project rule — model routing and ICSDS guardrails

Project scaffold only. Warp is not installed on the VPS.

## Routing
- Default tier: delivery.
- Escalate to architect for planning, architecture, security review, and hard debugging.
- Use micro for one-line edits, renames, formatting, and boilerplate.
- The operator chooses the concrete model.

## Output discipline
- An ICSDS envelope must validate against `context/handoff.schema.json` before it is presented as done.
- If you cannot validate, say so. Never claim validity without evidence.

## Hard stops
- Production systems, credentials, customer data, and destructive operations: stop and ask.
