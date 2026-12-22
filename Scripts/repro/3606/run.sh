#!/bin/bash
# #3606: run probe.swift. From the repo root. Replaces Sources/OCCTTest/main.swift for the run and
# restores it.
set -eu
backup=$(mktemp)
cp Sources/OCCTTest/main.swift "$backup"
trap 'cp "$backup" Sources/OCCTTest/main.swift; rm -f "$backup"' EXIT
cp Scripts/repro/3606/probe.swift Sources/OCCTTest/main.swift
swift build --product OCCTTest 2>&1 | tail -2
"$(swift build --show-bin-path)/OCCTTest"
