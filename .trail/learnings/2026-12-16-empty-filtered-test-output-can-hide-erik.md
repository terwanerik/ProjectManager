---
title: Empty filtered test output can hide a run where no tests ran
author: Erik
date: 2026-12-16
standing: true
id: l-24cfc80f
scope: repo
status: active
src: init-sessions
---

## Watch out
- Filtering the build tool's output returned nothing, but the test run had actually executed 0 tests with result "unknown". The test script was then changed to keep the raw log.
- In the code: Don't treat empty filtered xcodebuild output as a pass. Check the raw xcodebuild log, confirm the executed test count is above 0, and keep the raw log in the test script.

_From past Claude sessions here, Dec 16._
