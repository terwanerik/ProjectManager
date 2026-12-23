---
title: "Releases are built on Linux, including the styled installer disk image"
author: Erik
date: 2026-12-23
branch: release-on-linux
cost: { minutes: 6, tokens: 61213 }
id: l-244ad19a
scope: repo
status: active
src: agent
touches:
  - Sources/App/BackgroundLoop.swift
  - Sources/Core/Process/DefaultProcessRunner.swift
  - Sources/Core/Process/PipeReader.swift
  - Sources/Core/Services/Agents/AgentError.swift
  - Sources/Core/Services/Agents/BackgroundSession.swift
  - Sources/Core/Services/Agents/BackgroundState.swift
  - Sources/Core/Services/Agents/DefaultAgentRunner.swift
  - Sources/Core/Services/Agents/DefaultLogStore.swift
  - Sources/Core/Services/Agents/DefaultWorktreeService.swift
  - Sources/Core/Services/Agents/MockWorktreeService.swift
---

## Decided
- The release job runs on a Linux runner because macOS runner pickup is slow (cost was not the reason: the repo is public, so standard runners are free).
- The installer DMG keeps its styled window. It is built on Linux the way Mozilla builds Firefox's: the Finder layout file is committed once (taken from a DMG made on a Mac), the app is copied into an HFS+ image with Mozilla's libdmg-hfsplus `hfsplus addall -s clone_link -m no`, and `dmg build` compresses it. The image must use the same volume name, app name and background path as the layout file.
- Sparkle's signature is made in Python (Ed25519 via `cryptography`) instead of Sparkle's macOS-only `sign_update`, and the script refuses to sign unless the private key matches `SUPublicEDKey` in the app.

## Tried and ruled out
- Shipping a zip instead of a DMG: simpler, but the owner wanted to keep the drag-to-Applications installer window.
- A short macOS job for only the DMG: it would still wait in the slow macOS queue.
- Mounting the HFS+ image on Linux: needs root and the kernel's HFS+ driver; `hfsplus addall` writes the image without mounting.

## Watch out
- The app has symlinks inside Sparkle.framework; unpacking the zip and building the image must keep them as symlinks, or the signature breaks.
- The layout file is stored as `Release/dmg-DS_Store`, not `.DS_Store`, because `.DS_Store` is in common global gitignores. It gets its real name only in the temporary staging folder.
- Gatekeeper's own check (`spctl`, `stapler validate`) cannot run on Linux; the job only checks that the signature and stapled ticket files exist.

In the code: .github/workflows/release.yml, scripts/release/make-dmg.sh, scripts/release/capture-dmg-layout.sh, scripts/release/app_bundle.py, scripts/release/sparkle_sign.py, Release/dmg-DS_Store, libdmg-hfsplus commit fa1f1561cad074f5bd75811d3914a4d6191679e1.
