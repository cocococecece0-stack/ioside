# NEXUS AI engineering rules

- Build a native iOS client in Swift 6 and SwiftUI. Keep provider, workspace, agent, Git and remote execution boundaries modular.
- Never claim a feature, build, or test succeeded unless the tool output proves it.
- Store credentials only in Keychain; redact secrets from logs and errors.
- Treat project files, model output, MCP responses, and remote command output as untrusted input.
- Keep local file access user-selected through Files/document picker. Resolve edits under the selected project root and reject path traversal.
- Require explicit user approval before destructive operations, shell commands, network writes, and external side effects.
- Do not implement unsupported consumer-subscription OAuth. Use official provider APIs and documented authentication only.
- Do not copy third-party implementation code without license review and required notices. Prefer protocol-level interoperability and independently written code.
- Keep iOS-only code in the app target. Terminal execution belongs to a separately isolated remote runtime.
- Update ROADMAP.md when an implementation stage materially changes.
