#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
dynamac_test_dir=$(mktemp -d /private/tmp/dynamac-reader-tests.XXXXXX)
trap 'rm -rf "$dynamac_test_dir"' EXIT
for mode in account-switch normal timeout malformed delayed; do
    cp Tests/CodexAccountReaderRegression/fixture.py "$dynamac_test_dir/$mode.py"
    chmod +x "$dynamac_test_dir/$mode.py"
done
swiftc -parse-as-library -module-cache-path /private/tmp/dynamac-reader-module-cache \
    DynamacXPCHelper/CodexAccountUsageReader.swift \
    DynamacApp/Dynamac/CodexAccountUsagePayload.swift \
    Tests/CodexAccountReaderRegression/main.swift -o "$dynamac_test_dir/regression"
"$dynamac_test_dir/regression" "$dynamac_test_dir"
