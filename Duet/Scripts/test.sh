#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Serial execution avoids EXC_BREAKPOINT in SwiftData on RAM-constrained machines
# (8GB M1) where many parallel ModelContainers compete for memory.
xcodebuild test \
  -scheme Duet \
  -destination 'platform=iOS Simulator,id=664A808D-E77D-4B6D-B687-66D44CF8F60C' \
  -only-testing:DuetTests \
  -parallel-testing-enabled NO \
  -quiet
