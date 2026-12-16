---
name: icsds-envelope
description: Build and validate a context envelope against the ICSDS handoff schema.
---

# ICSDS envelope

1. Read `/etc/vps/icsds/context/handoff.schema.json`.
2. Fill the required fields. Do not include tokens, passwords, or transcripts.
3. If you cannot validate the JSON, say so. Do not claim the envelope is valid.
