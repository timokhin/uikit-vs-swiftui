---
name: agent-token-measurement
description: Measure coding-agent implementation and repair effort using actual Codex CLI usage telemetry in independent, matched experiments.
---

# Agent token measurement

This repository's public reproducibility workflow summarizes the procedure applied in the variable-height UI experiment. It does not contain proprietary prompt templates or hidden service instructions.

1. Choose a neutral specification, deterministic fixture, and comparable output contract before generation. Capture their hashes.
2. Place the same inputs into two independent scratch workspaces; neither receives the other's source or prior implementation. Use the same model, reasoning effort, tool constraints, and output scope. Do not copy production code or data.
3. Use a normally authorized Codex CLI session with `codex exec --json --ephemeral --sandbox workspace-write`, explicit model and effort, and a distinct working directory. Work in ordinary isolated workspace permissions. Disallow runtime testing during generation so the independent harness evaluates the first output.
4. Save the actual `turn.completed.usage` object (input tokens, cached input, output/reasoning tokens where emitted) and exit status; record UTC wall times and output source SHA-256. Do not invent missing token fields. Cached input is a subset of input; reasoning output is a subset of output. Don't add these subsets a second time.
5. Freeze generated code and the independent functional verdict. Send only the reproduced failing assertion or diagnostic to the responsible implementation agent, recording every measured repair as a separate phase. Record scope changes separately from repairs.
6. Aggregate across the execution path to the same verified contract. Report initial generation, additional requested scope, and repair phases separately; input/cached/uncached/output and wall time. One sample isn't generalizable; cache and service latency can differ. Subscription usage is not an invoice. Only estimate monetary charge when verified rates for the actual model and account type are available.
7. Publish only compact usage objects, sanitized timings/hashes and source snapshots; never publish credentials, full internal traces, unrelated local logs, home paths, or private agent reasoning.

Reference: [OpenAI's CLI eval example](https://developers.openai.com/blog/eval-skills).
