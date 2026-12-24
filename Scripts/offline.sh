#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$1"
runtime="${SHERPA_ROOT:-$PWD/.build/sherpa-2.0.2/sherpa_onnx}"
if [[ ! -d "$runtime" && -z "${SHERPA_ROOT:-}" ]]; then
  "${UV_BIN:-$HOME/.local/bin/uv}" pip install --target "$(dirname "$runtime")" \
    --only-binary :all: --no-deps sherpa-onnx-core==2.0.2
fi
(cd "$runtime" && shasum -a 256 -c - <<'SUMS'
1f738de63a206328253ff471edda96b011fa1bd6f2a028f82967a7761abc2edd  include/sherpa-onnx/c-api/c-api.h
b0613d0ae53199a83b05fa48e169211498e9d40d54beaa372068ebe5ec5b0929  lib/libonnxruntime.dylib
87aabc290e11de363070e5758eab91f162dda527674b9ad586ade716805b2b5f  lib/libsherpa-onnx-c-api.dylib
SUMS
)
mkdir -p "$out"/{Helpers,Frameworks,Resources}
cp Helper/{Sherpa,ONNXRuntime}-LICENSE "$out/Resources/"
for lib in libonnxruntime.dylib libsherpa-onnx-c-api.dylib; do
  cp "$runtime/lib/$lib" "$out/Frameworks/"
  codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$out/Frameworks/$lib"
done
xcrun clang -O2 -Wall -Wextra -mmacosx-version-min=14.0 -I"$runtime/include" \
  Helper/offline.c -L"$runtime/lib" -lsherpa-onnx-c-api \
  -Wl,-rpath,@executable_path/../Frameworks -o "$out/Helpers/felt-asr"
codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$out/Helpers/felt-asr"
