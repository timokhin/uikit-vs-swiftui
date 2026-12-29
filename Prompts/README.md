# Experimental user prompts

These are the task-level prompts used for Round 2, with only the framework parameter templated; the common public specification is `../PROTOCOL.md`, the pinch scope change is `../PINCH-ADDENDUM.md`, and the fixture is `../Harness/Common/BenchFixture.swift`. Private project identifiers have been removed from the public specification without changing the technical acceptance contract.

- [Initial generation](01-initial-generation.md) — identical prompt for each framework except `{framework}`.
- [Interactive pinch refinement](02-interactive-pinch-refinement.md) — separate new requirement given to both independent agents.
- [SwiftUI compilation repair 1](03-compile-repair-1.md) — combined with the [actual sanitized compiler diagnostic](Diagnostics/swiftui-compile-repair-1.txt) after independent typechecking.

- [SwiftUI runtime repair 1](04-swiftui-runtime-repair-1.md) — [observed failures and exact expectations](Diagnostics/swiftui-runtime-repair-1.txt) for actual task identity and horizontal swipe.

Run the prompts independently against the corresponding scratch version. The measured usage is in `../AgentUsage/` and `../Evidence/agent-usage.csv`. The reusable CLI tool in `../Tools/measure-agent.py` reproduces the workflow using the same model/effort settings where available. Prompts are the experiment instructions, not private system messages, model reasoning or proprietary service configuration.

Round 1's available original acceptance protocol is [separately preserved](../Round1/PROTOCOL.md); do not infer missing original conversation instructions.
