# Physical-device follow-up

Use the shared test92 source here (identical to measured source, SHA-256 f7162eeeb6c55f9aa35edda6d78385f5378ce70db11f48ed75db8e1850a8829a). The test asserts starting position, actual scrolling and reset outside the metric window. It measures a single fast upward swipe at a time, with explicit warm-up and XCTest's automatic discarded warm-up invocation.

On a compatible connected, unlocked and user-authorized iPhone with Developer Mode and ordinary Apple development signing already configured, from repository root:

```bash
BENCH_DEVICE='<your device identifier>' BENCH_TEAM='<your authorized development team>' BENCH_ORDER=AB ./reproduce-physical.sh
```

This creates an isolated scratch copy and installs the two benchmark apps and UI-test runners on that device. Do not use a device you are not authorized to test. No account/profile registration requests or bypass flags are included. If the existing provisioning setup cannot sign the isolated bundle identifiers, stop and configure your own test signing normally. The runner never resets a personal device or changes other apps, and retains local diagnostic files and test artifacts. For a stronger experiment use `BENCH_ORDER=ABBA` (default). The published measurement covers only one AB order, not a completed ABBA.

The reproduction wrapper leaves the final functional harness and app sources unchanged. The runner was adapted after the original capture only to choose AB vs ABBA without stopping the coordinator. Both app source hashes, test source hash, raw per-metric data, compact logs and limitations are in [the evidence](../Evidence/physical/README.md). Do not publish raw local logs or device identifiers.
