# NEXUS AI

Native iPhone AI IDE foundation. The current vertical slice includes a SwiftUI shell, user-selected folder import into app-private storage, recursive text-file listing/edit/save, Keychain credential storage, and a connectivity check for OpenAI-compatible `/models` endpoints.

## Build

Requirements: macOS, Xcode, and XcodeGen.

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project NexusAI.xcodeproj -scheme NexusAI -destination 'platform=iOS Simulator,name=iPhone 16' build
```

GitHub Actions generates the Xcode project on macOS, builds for iOS Simulator, runs the unit test target, and creates an unsigned device `.ipa` artifact. Download `NEXUSAI-unsigned-IPA` from the successful workflow run. It contains `Payload/NexusAI.app`; it is intentionally not signed and must be signed with your Apple Developer identity before installation on iPhone. This Windows development environment does not have Swift or Xcode, so the build must be verified by the GitHub workflow.

## Current limits

- Imported folders are copied into the app container. Edits currently affect that copy, not the original Files location.
- The provider screen stores an API key in Keychain and checks the endpoint's model-list route. It does not yet send chat completions, stream responses, implement OAuth, or verify model capabilities.
- No local shell or arbitrary process execution exists. Terminal, agents, Git/GitHub, MCP, and plugins remain roadmap work.
- Workspace editor accepts UTF-8 files up to 2 MB. There is no syntax highlighting, diff, undo history, or multi-tab support yet.

See [RESEARCH.md](RESEARCH.md), [ROADMAP.md](ROADMAP.md), and [AGENTS.md](AGENTS.md).
