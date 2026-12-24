#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
root="$PWD"
mkdir -p .build/checks
(cd Tests && go build -mod=readonly -o "$root/.build/checks/mock" fixture.go)
cat Felt/Core/Session.swift >.build/checks/main.swift
sed -n '/^func verify()/,$p' Design/SessionSpec.swift >>.build/checks/main.swift
swift -swift-version 6 .build/checks/main.swift
xcrun swiftc -swift-version 6 -target "$(uname -m)-apple-macos14.0" -parse-as-library Felt/App/Model.swift Felt/App/Utilities.swift Felt/Core/*.swift Felt/Services/*.swift Felt/Platform/Microphone.swift Felt/Platform/MicCheck.swift Felt/Platform/LoginItem.swift Felt/Platform/Target.swift Tests/Contract.swift -o .build/checks/contract
app="${FELT_APP_PATH:-.build/Build/Products/${CONFIGURATION:-Debug}/Felt.app}"
.build/checks/contract .build/checks/mock "$app/Contents" "${FELT_TEST_PLUGIN:-}"
