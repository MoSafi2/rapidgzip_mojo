#!/usr/bin/env bash
set -euo pipefail
for file in tests/reject/*.mojo; do
    if mojo build -I . --emit llvm "$file" -o .deps/reject.ll >.deps/reject.log 2>&1; then
        echo "Unexpected compilation success: $file"
        exit 1
    fi
    case "$file" in
        */escape.mojo) reason='ImmStaticOrigin' ;;
        */mutate.mojo) reason='uninitialized value' ;;
        */replace.mojo) reason='invalidated interior reference' ;;
    esac
    grep -F "$reason" .deps/reject.log || { cat .deps/reject.log; exit 1; }
done
