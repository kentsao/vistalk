# Vistalk security posture

Local-first by design: user data never leaves the device, and AI traffic never
leaves the user's own machines. This document records the concrete protections
on each platform and the threat model they answer to.

## Threat model

| Input | Trusted? | Why |
|---|---|---|
| Learner-typed text | yes | The device owner talking to their own tutor |
| Bundled seed pack (pack.json + images) | yes | Built by our pipeline, ships inside the signed app bundle |
| Ollama HTTP responses | **no** | The user can point Settings at any host; a LAN host or spoofed `.local` name could answer |

The untrusted path is therefore *model server → app*. Handling:

- Responses are decoded with strict `Codable` structs (no `NSCoding`, no dynamic
  deserialization) — malformed data throws, it cannot execute.
- Every server-controlled string is rendered exclusively through SwiftUI
  `Text`/`Label` verbatim initializers — never a WebView, never attributed
  HTML, never `openURL`. Model output cannot become markup or a link.
- `URLSessionConfiguration.ephemeral` keeps model traffic out of on-disk caches.
- Only the learner's practice text and the scenario's facts are ever sent, and
  only to the host the user explicitly configured in Settings.

## macOS

- **App Sandbox** enabled (`Vistalk.entitlements`), with exactly two
  entitlements: `com.apple.security.network.client` (outgoing connections only)
  and `com.apple.security.device.audio-input` (microphone for voice input). No
  server socket, no file access outside the container.
- **Hardened Runtime** enabled for Release builds (`flags=0x10002 adhoc,runtime`
  verified via `codesign -d -vv`). Debug builds disable it automatically because
  SwiftUI previews' debug dylib is incompatible — expected Xcode behavior.

## iOS

- **App Transport Security** stays at the HTTPS-only default for the internet.
  The only exception is `NSAllowsLocalNetworking` — the narrowly scoped key
  covering `.local` hostnames and local IPs — so the iPhone can reach the Mac's
  Ollama. Plain HTTP to any internet host remains blocked. No
  `NSAllowsArbitraryLoads`.
- **Local Network privacy prompt**: `NSLocalNetworkUsageDescription` explains
  exactly why the permission is requested (connecting to the user's own Mac).
- iOS apps are always sandboxed; no extra entitlements are declared.

## User photos (both platforms)

- Photos are chosen via the system pickers only: `PhotosPicker` (out-of-process
  — the app never gets library access, just the picked item) and, on macOS, the
  open panel backed by the `files.user-selected.read-only` entitlement (read
  access to exactly the file the user picked, nothing else).
- Only the ≤1024px downscaled JPEG is kept, inside the app container
  (`Application Support/UserPhotos`); the original is never copied or uploaded.
- The downscaled photo is sent only to the user-configured model server for
  scenario generation — same trust boundary as all other model traffic.

## On-device assessment engine (iOS 26 / macOS 26+)

- With the Apple Intelligence engine selected, assessments run in the system
  on-device model (Foundation Models framework): the learner's text leaves the
  process only to the OS model — **no network traffic at all** on the practice
  path. Photo import still uses the configured Ollama server until the
  framework's image input ships (fall 2026 SDKs).

## Voice input (both platforms)

- Speech recognition runs with `requiresOnDeviceRecognition = true`: audio is
  transcribed by the OS **on the device** and recognition fails rather than
  falling back to Apple's servers. Raw audio is never stored, never uploaded,
  and never sent to the model server — only the final text the learner submits.
- `NSMicrophoneUsageDescription` and `NSSpeechRecognitionUsageDescription`
  state this plainly in the system permission prompts.

## Data at rest

- SwiftData store (scenarios, attempts, scores) lives in the app's sandboxed
  container, covered by platform file-level encryption (FileVault / iOS Data
  Protection).
- UserDefaults holds only the Ollama URL and model name — no secrets exist in
  the app at all (no API keys, no tokens, no accounts).

## Known accepted risks

1. **Plaintext HTTP to Ollama on the LAN** (iPhone→Mac mode). Ollama does not
   serve TLS; an attacker on the same Wi-Fi could spoof the Mac's `.local` name
   and read practice text / fabricate feedback. Accepted for now: exposure is
   limited to low-sensitivity practice sentences, and responses are confined to
   display-only sinks (verified in review). Revisit before any public release —
   options: user-confirmed host pinning, or a TLS proxy in front of Ollama.
2. **Server-supplied scores are unclamped** — a hostile server could send
   absurd numbers; purely cosmetic, SwiftUI clamps drawing.

## Review log

- 2026-07-17 — `/security-review` (agent-assisted) over milestones 2+3:
  **no HIGH or MEDIUM findings**. Attack surfaces checked: Ollama response
  handling, ATS scope, entitlements, deserialization, path traversal, secrets,
  data exposure, caching.
