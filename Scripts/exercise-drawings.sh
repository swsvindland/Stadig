#!/bin/zsh
# Makes the drawings on Stadig Lift's exercise pages and writes them into its asset catalog.
# The recipes are in Scripts/exercise-drawings/main.swift; whose art it is, in ATTRIBUTION.md beside them.
# The app ships without them until their artist agrees (docs/lift.md, How to do it): do not commit what this writes before then.
set -euo pipefail
cd "${0:A:h}/exercise-drawings"
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
xcrun swiftc -O -swift-version 5 -o "$build/draw" Outline.swift main.swift
"$build/draw"
