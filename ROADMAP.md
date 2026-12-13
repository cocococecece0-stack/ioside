# NEXUS AI Roadmap

Research readiness reflects evidence-backed survey coverage. Code readiness counts only behavior that has been built and verified; files that have not run on an iOS toolchain remain at 0%.

| Stage | Scope | Status | Verified readiness |
|---|---|---|---:|
| 0 | Research and architecture | In progress; official-repository survey done, full source/dependency and auth-policy audit remains | 60% |
| 1 | App foundation, navigation, local storage, security | Implemented as source, not yet built or runtime-verified | 0% |
| 2 | Workspace, editor, search, diff | Planned | 0% |
| 3 | Providers, models, routing, streaming | Initial endpoint/key, model-list check, and chat streaming source added; not yet built or runtime-verified | 0% |
| 4 | Chat and context | Planned | 0% |
| 5 | Agent engine and safe tools | Planned | 0% |
| 6 | Git and GitHub | Planned | 0% |
| 7 | Terminal and remote runtime | Planned | 0% |
| 8 | MCP and plugins | Planned | 0% |
| 9 | Multi-agent orchestration | Planned | 0% |
| 10 | Polish, release, end-to-end verification | Planned | 0% |

## Next work

1. Build and launch the SwiftUI shell on a macOS runner; resolve compile or simulator issues.
2. Add executable tests for workspace path containment, import collisions, and Keychain storage.
3. Implement chat completions and server-sent event streaming behind provider adapters.
4. Add write-back to the user-selected document provider, editing safeguards, and Git-backed history.
5. Add remote execution only through an explicit isolated runtime protocol.

## Environment note

The initial implementation environment is Windows and has Git but no Swift compiler or Xcode. iOS compilation must run on a macOS runner; no IPA is claimed until one is actually produced.
