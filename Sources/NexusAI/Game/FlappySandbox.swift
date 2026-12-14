import SwiftUI
import Combine

struct FlappyGameSnapshot: Codable, Equatable {
    let tick: Int
    let birdY: Double
    let birdVelocity: Double
    let nextPipeX: Double
    let gapTopY: Double
    let gapBottomY: Double
    let score: Int
    let isGameOver: Bool
}

enum FlappyAgentAction: String, Codable {
    case flap
    case noop
    case restart
}

/// In-app game sandbox: the agent sees the numeric state ("frame") and
/// decides flap/noop. Controlling other iOS apps is blocked by the iOS
/// sandbox, so "see and act" works inside IIde only — by design.
@MainActor
final class FlappySandboxController: ObservableObject {
    @Published var birdY: Double = 220
    @Published var birdVelocity: Double = 0
    @Published var pipeX: Double = 340
    @Published var gapCenterY: Double = 210
    @Published var score: Int = 0
    @Published var tickCount: Int = 0
    @Published var isGameOver: Bool = false
    @Published var isAgentLoopRunning: Bool = false
    @Published var lastAgentDecision: String = "Ожидание запуска"

    let playfieldWidth: Double = 340
    let playfieldHeight: Double = 440
    let birdX: Double = 85
    let birdRadius: Double = 14
    let pipeWidth: Double = 54
    let gapHeight: Double = 126

    private let gravity: Double = 0.42
    private let flapImpulse: Double = -7.2
    private let pipeSpeed: Double = 3.2
    private var passedCurrentPipe = false

    func reset() {
        birdY = playfieldHeight * 0.48
        birdVelocity = 0
        pipeX = playfieldWidth + 40
        gapCenterY = Double.random(in: 120...(playfieldHeight - 120))
        score = 0
        tickCount = 0
        isGameOver = false
        passedCurrentPipe = false
        lastAgentDecision = "Сброс игры"
    }

    func step(action: FlappyAgentAction) {
        if action == .restart {
            reset()
            return
        }
        guard !isGameOver else { return }

        tickCount += 1
        if action == .flap {
            birdVelocity = flapImpulse
        }
        birdVelocity += gravity
        birdY += birdVelocity
        pipeX -= pipeSpeed

        if !passedCurrentPipe, (pipeX + pipeWidth) < birdX {
            passedCurrentPipe = true
            score += 1
        }
        if pipeX + pipeWidth < -20 {
            pipeX = playfieldWidth + 30
            gapCenterY = Double.random(in: 125...(playfieldHeight - 125))
            passedCurrentPipe = false
        }
        checkCollisions()
    }

    private func checkCollisions() {
        if birdY - birdRadius <= 0 || birdY + birdRadius >= playfieldHeight {
            isGameOver = true
            return
        }
        let gapTop = gapCenterY - gapHeight / 2
        let gapBottom = gapCenterY + gapHeight / 2
        let birdLeft = birdX - birdRadius
        let birdRight = birdX + birdRadius
        let overlapsX = birdRight > pipeX && birdLeft < (pipeX + pipeWidth)
        if overlapsX {
            let hitsTop = (birdY - birdRadius) < gapTop
            let hitsBottom = (birdY + birdRadius) > gapBottom
            if hitsTop || hitsBottom {
                isGameOver = true
            }
        }
    }

    func snapshot() -> FlappyGameSnapshot {
        FlappyGameSnapshot(
            tick: tickCount,
            birdY: (birdY * 10).rounded() / 10,
            birdVelocity: (birdVelocity * 100).rounded() / 100,
            nextPipeX: (pipeX * 10).rounded() / 10,
            gapTopY: ((gapCenterY - gapHeight / 2) * 10).rounded() / 10,
            gapBottomY: ((gapCenterY + gapHeight / 2) * 10).rounded() / 10,
            score: score,
            isGameOver: isGameOver
        )
    }

    /// Fast local autopilot heuristic (no tokens spent).
    func heuristicAction() -> FlappyAgentAction {
        if isGameOver { return .restart }
        let targetY = gapCenterY + 8
        if birdY > targetY && birdVelocity > -1.5 {
            return .flap
        }
        return .noop
    }

    /// LLM agent loop: state -> model decision -> action, up to 240 ticks.
    func runLLMAgentLoop(
        decideAction: @escaping (FlappyGameSnapshot) async throws -> FlappyAgentAction
    ) async {
        guard !isAgentLoopRunning else { return }
        isAgentLoopRunning = true
        defer { isAgentLoopRunning = false }

        if isGameOver { reset() }

        for _ in 0..<240 {
            guard isAgentLoopRunning else { break }
            let snap = snapshot()
            if snap.isGameOver {
                lastAgentDecision = "Game Over (счёт: \(snap.score))"
                break
            }
            do {
                let action = try await decideAction(snap)
                lastAgentDecision = "Tick \(snap.tick): \(action.rawValue) (score \(snap.score))"
                step(action: action)
            } catch {
                lastAgentDecision = "Ошибка агента: \(error.localizedDescription)"
                break
            }
            try? await Task.sleep(for: .milliseconds(90))
        }
    }
}

struct FlappyAgentSandboxView: View {
    @StateObject private var game = FlappySandboxController()
    @State private var localAutopilotTask: Task<Void, Never>?

    /// Connect your LLM call here: snapshot in, action out.
    var llmDecisionHandler: ((FlappyGameSnapshot) async throws -> FlappyAgentAction)?

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("IIde Game Sandbox · Flappy")
                            .font(.headline)
                        Text(game.lastAgentDecision)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text("Score: \(game.score)")
                        .font(.title3.monospacedDigit().bold())
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.black.opacity(0.88))

                    let gapTop = game.gapCenterY - game.gapHeight / 2
                    let gapBottom = game.gapCenterY + game.gapHeight / 2

                    Rectangle()
                        .fill(Theme.green.opacity(0.85))
                        .frame(width: game.pipeWidth, height: max(0, gapTop))
                        .position(x: game.pipeX + game.pipeWidth / 2, y: max(0, gapTop) / 2)

                    let bottomHeight = max(0, game.playfieldHeight - gapBottom)
                    Rectangle()
                        .fill(Theme.green.opacity(0.85))
                        .frame(width: game.pipeWidth, height: bottomHeight)
                        .position(x: game.pipeX + game.pipeWidth / 2, y: gapBottom + bottomHeight / 2)

                    Circle()
                        .fill(game.isGameOver ? Color.red : Color.yellow)
                        .frame(width: game.birdRadius * 2, height: game.birdRadius * 2)
                        .position(x: game.birdX, y: game.birdY)

                    if game.isGameOver {
                        VStack(spacing: 8) {
                            Text("GAME OVER")
                                .font(.title2.bold())
                                .foregroundStyle(.white)
                            Button("Сыграть снова") {
                                game.reset()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(16)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .frame(width: game.playfieldWidth, height: game.playfieldHeight)
                .clipped()
                .onTapGesture {
                    game.step(action: .flap)
                }

                HStack(spacing: 10) {
                    Button("Flap") {
                        game.step(action: .flap)
                    }
                    .buttonStyle(.bordered)

                    Button(localAutopilotTask == nil ? "Локальный бот" : "Стоп бот") {
                        toggleLocalAutopilot()
                    }
                    .buttonStyle(.borderedProminent)

                    Button(game.isAgentLoopRunning ? "Стоп AI" : "AI играет") {
                        toggleLLMAgent()
                    }
                    .buttonStyle(.bordered)
                    .disabled(llmDecisionHandler == nil)

                    Button("Сброс") {
                        stopAllLoops()
                        game.reset()
                    }
                    .buttonStyle(.bordered)
                }
                .font(.subheadline)

                Text("Агент видит только числовое состояние кадра (позиция, скорость, проём трубы) и выбирает flap/noop. Чужие приложения iOS так управлять нельзя — песочница Apple это запрещает.")
                    .font(.caption2).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .onDisappear {
            stopAllLoops()
        }
    }

    private func toggleLocalAutopilot() {
        if let task = localAutopilotTask {
            task.cancel()
            localAutopilotTask = nil
            game.lastAgentDecision = "Локальный бот остановлен"
            return
        }
        if game.isGameOver { game.reset() }
        localAutopilotTask = Task { @MainActor in
            while !Task.isCancelled && !game.isGameOver {
                let action = game.heuristicAction()
                game.step(action: action)
                game.lastAgentDecision = "Бот: \(action.rawValue) · Score \(game.score)"
                try? await Task.sleep(for: .milliseconds(35))
            }
            localAutopilotTask = nil
        }
    }

    private func toggleLLMAgent() {
        if game.isAgentLoopRunning {
            game.isAgentLoopRunning = false
            return
        }
        guard let handler = llmDecisionHandler else { return }
        Task {
            await game.runLLMAgentLoop(decideAction: handler)
        }
    }

    private func stopAllLoops() {
        localAutopilotTask?.cancel()
        localAutopilotTask = nil
        game.isAgentLoopRunning = false
    }
}
