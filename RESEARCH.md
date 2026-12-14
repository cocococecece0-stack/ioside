# NEXUS AI technical research

Research snapshot: 2026-12-13. This is an architecture and licensing survey based on official repository documentation and license files. It is not a line-by-line audit of every project or a legal opinion. Upstream repositories change; re-check licenses, terms, and API policies before adopting code or shipping integrations.

## Findings by project

| Project | Useful ideas | Reuse and constraints |
|---|---|---|
| [OpenCode](https://github.com/anomalyco/opencode) | Provider abstraction, tool registry, session-oriented agent core, file tools | Repository identifies MIT license. Reuse only after reviewing exact files/dependencies and preserving notices. Better initial choice: independently implement compatible interfaces. |
| [OpenAI Codex](https://github.com/openai/codex) | Sandboxed tool execution, approval boundaries, agent loop and structured events | Repository is Apache-2.0. Include license/NOTICE obligations if code is ever reused. Codex product login is not equivalent to API credentials. |
| [Claude Code](https://github.com/anthropics/claude-code) | Agent workflow and project context conventions | Public repo license says all rights reserved; do not copy implementation. Anthropic API access is separate from Claude consumer subscriptions; use documented API. |
| [Gemini CLI](https://github.com/google-gemini/gemini-cli) | Modular core/CLI split, policy and confirmation bus, MCP, fallback and subagents | Apache-2.0. Its own terms warn against using CLI OAuth outside allowed client contexts; do not transplant its auth flow into this app. |
| [Qwen Code](https://github.com/QwenLM/qwen-code) | Provider configurability, CLI agent workflow | Repository license is Apache-2.0. Its current auth docs list methods with distinct terms; do not transplant OAuth without reviewing supported-client restrictions. No implementation copied in this stage. |
| [Aider](https://github.com/Aider-AI/aider) | Repository map, focused context, patch-based edits, Git checkpoints | Check current license and dependency notices at the point of reuse. Architecture can be independently adapted. |
| [Continue](https://github.com/continuedev/continue) | Context providers, rules, model/provider abstraction, IDE adapters | Public project is Apache-2.0 according to repository metadata; inspect package-specific notices. Avoid porting VS Code-only components to iOS. |
| [Cline](https://github.com/cline/cline) | Plan/Act separation, human approval, task checkpoints, MCP and provider adapters | Repository states Apache-2.0. Separate reusable core/API surfaces from VS Code integration and audit dependencies. |
| [VS Code](https://github.com/microsoft/vscode) | Extension host, language services, editor/workbench separation | MIT-licensed parts still carry attribution and third-party notices. The Electron/desktop workbench is not an iOS UI to embed; use LSP-compatible remote services where useful. |
| [MCP](https://github.com/modelcontextprotocol/modelcontextprotocol) | Standardized tools/resources/prompts protocol and schemas | Specification repository MIT. MCP is a protocol, not a sandbox: require per-server capabilities, user consent, timeouts, and trust boundaries. |

Official source references: [OpenCode](https://github.com/anomalyco/opencode), [Codex license](https://github.com/openai/codex/blob/main/LICENSE), [Claude Code license](https://github.com/anthropics/claude-code/blob/main/LICENSE.md), [Gemini CLI license and usage terms](https://github.com/google-gemini/gemini-cli/blob/main/docs/resources/tos-privacy.md), [Qwen Code license](https://github.com/QwenLM/qwen-code/blob/main/LICENSE) and [auth terms](https://github.com/QwenLM/qwen-code/blob/main/docs/users/support/tos-privacy.md), [Aider](https://github.com/Aider-AI/aider), [Continue](https://github.com/continuedev/continue), [Cline](https://github.com/cline/cline), [VS Code license](https://github.com/microsoft/vscode/blob/main/LICENSE.txt), [MCP specification](https://github.com/modelcontextprotocol/modelcontextprotocol), [Apple security-scoped directory access](https://developer.apple.com/documentation/uikit/providing-access-to-directories).

## Architectural conclusions

- **Native client vs. execution service:** iOS can provide user-authorized local file access, editing, API calls, and a responsive UI. It does not provide a general-purpose shell for arbitrary binaries. Put Linux terminal, build tools, and untrusted code execution in an isolated remote workspace with short-lived credentials and explicit user consent.
- **Provider layer:** define a provider protocol for model listing, capabilities, and streaming; implement provider-specific request/response adapters rather than assuming all APIs are identical. OpenAI-compatible endpoints are a useful first adapter, not a universal guarantee.
- **Credentials and OAuth:** API keys and refresh tokens belong in Keychain. Use authorization-code with PKCE/device flow only where the provider officially offers third-party-client support. Never request account passwords or reuse first-party CLI tokens.
- **Agent loop:** persist each turn, plan, tool call, approval, result, and verification as typed events. Tool schemas are explicit and scoped to a selected workspace. Separate proposal from execution; destructive/file/network commands require policy checks and approval.
- **File tools:** use security-scoped bookmarks/document picker on iOS, canonicalize and constrain paths to workspace root, cap file sizes, and show diffs/checkpoints before applying model edits. A model response is untrusted input. The initial workspace copies the selected directory to app storage; sync-back to the original folder is not implemented yet.
- **Context and memory:** retrieve relevant files through search/indexing and include explicit project instructions (AGENTS.md, CLAUDE.md). Track provenance and token budgets. Never upload an entire project by default.
- **Multi-agent:** use independent worktrees or serialized write leases. Share structured artifacts and budget; do not allow concurrent writers on the same checkout.
- **Git and GitHub:** keep local Git operations in a supported library or remote runtime. Use GitHub's official OAuth/device authorization and API with least-privilege scopes; preview commits and PRs before external writes.
- **Plugins/MCP:** prefer remote MCP over executing third-party code in-process. Apply allowlists, capability permissions, transport authentication, timeouts, output limits, and user-visible audit history.
- **Editor:** use native text editing as a baseline and isolate syntax/LSP services behind adapters. Desktop extension APIs cannot simply run on iOS.

## iOS feasibility map

| Capability | iPhone implementation boundary |
|---|---|
| Project browse/edit/import | Native via Files picker, security-scoped URLs, local app storage; document-provider availability varies. |
| Provider API/streaming | Native URLSession. Secrets in Keychain. Provider terms and model features remain provider-specific. |
| Agent file tools | Native sandboxed operations on user-selected workspace; diff preview, path checks, undo/checkpoints. |
| General shell/build/test | Remote runtime or SSH/cloud workspace. No arbitrary local process execution assumption. |
| Git | Local Git library only if compatible with iOS packaging and license; otherwise remote runtime/GitHub API. |
| GitHub | Official APIs and supported OAuth flow; token scopes and write actions need least privilege. |
| MCP | Client transport feasible; third-party MCP server process hosting belongs remotely or on an external host. |
| Plugins | Declarative/remote capabilities, not arbitrary downloaded native executable code. |
| Multi-agent | Orchestrator may be remote or API-driven; isolate write workers via worktrees/leases. |

## Auth and product constraints

ChatGPT Plus/Pro and Claude Pro subscriptions do not automatically imply API entitlements. Consumer app login must not be mislabeled as API auth. Only ship provider login flows documented for external clients. Never collect provider passwords. For the initial vertical slice, an API-compatible endpoint and user-supplied API key are the supported path; additional first-party adapters require per-provider policy and API review.

## Stage 0 revision (14 декабря 2026)

Повторная сверка с целями проекта и уточнение архитектурных решений:

- Адаптеры провайдеров: выбран единый OpenAI-совместимый транспорт с конфигурируемыми `baseURL`, заголовками и ключом из Keychain. Это покрывает OpenAI, Gemini (OpenAI-совместимый endpoint), DeepSeek, Qwen, OpenRouter, Together, Groq, Mistral, xAI, Ollama, LM Studio и пользовательские роутеры без копирования чужого кода. Anthropic Messages API требует отдельного адаптера — в текущем релизе поддержан только совместимый слой.
- Агентный цикл: Plan → Context → Tool → Verify → Report. Инструменты объявлены явно и ограничены выбранным корнем проекта. Модель не может произвольно выполнять код: доступен фиксированный набор инструментов с подтверждением опасных операций.
- Мультиагент: последовательный конвейер ролей с передачей структурированного отчёта. Одновременная запись в один файл исключена сериализацией: агенты выполняются по очереди. Изолированные worktree-ы — следующий этап.
- Терминал: локальный безопасный набор команд (без `fork/exec`) и удалённая среда с белым списком команд и запретом shell-метасимволов (`RemoteRuntime/server.mjs`). Нативная реализация SSH-клиента третьей стороной остаётся вне текущего этапа.
- GitHub: официальный Device Flow через `github/login/device/code` и `login/oauth/access_token`, пользовательский Client ID, токен в Keychain. Подписки ChatGPT/Claude не приравниваются к API-доступу.
- MCP: клиент JSON-RPC по HTTP с явным списком инструментов и таймаутами. Серверы работают вне приложения.
- Лицензии: повторно подтверждено — исходный код upstream-проектов не копировался. Использованы только протоколы и общедоступные API-контракты; при включении библиотек нужно сохранить NOTICE.

## Research limitations

This stage did not clone or audit complete source trees, transitive dependency licenses, OAuth policies for every named provider, or every platform capability. No upstream code is included. Before integrating a library, record the exact version, license, notices, and security posture.
