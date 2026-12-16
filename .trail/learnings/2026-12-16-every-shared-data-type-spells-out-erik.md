---
title: Every shared data type spells out its own public constructor
author: Erik
date: 2026-12-16
standing: true
id: l-a6e2b6d0
scope: repo
status: active
src: init-sessions
---

## Decided
- The build failed because Swift's automatic initializers are only internal, so public default arguments could not use them. A proposal to skip writing them out was overruled.
- In the code: Give every `public struct` model an explicit `public init`; do not rely on the implicit memberwise initializer.

_From past Claude sessions here, Dec 16._
