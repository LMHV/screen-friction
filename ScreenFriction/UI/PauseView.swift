import SwiftUI

public struct PauseView: View {
    public let session: PauseSession
    public let router: FrictionRouter

    public init(session: PauseSession, router: FrictionRouter = .shared) {
        self.session = session
        self.router = router
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { context in
            let snapshot = CountdownModel.snapshot(
                startedAt: session.startedAt,
                now: context.date,
                durationSeconds: session.holdSeconds
            )
            PauseContentView(
                session: session,
                snapshot: snapshot,
                router: router
            )
        }
    }
}

private struct PauseContentView: View {
    let session: PauseSession
    let snapshot: CountdownSnapshot
    let router: FrictionRouter

    var body: some View {
        ZStack {
            ThresholdBackdrop()

            VStack(spacing: 24) {
                header
                cardStack
                footer
            }
            .frame(maxWidth: 440, maxHeight: .infinity)
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
        }
        .onChange(of: snapshot.isReady) { _, isReady in
            if isReady {
                router.handleReadyReached()
            }
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            ThresholdEmblem(isBreathing: !snapshot.isReady, size: 72)

            HStack(spacing: 8) {
                Text("\(session.appName.uppercased()) · \(snapshot.isReady ? "PASE" : "PAUSA")")
                    .font(ThresholdTheme.microLabelFont())
                    .tracking(2.0)
                    .foregroundStyle(ThresholdTheme.inkSecondary)

                if session.isPreview {
                    Text("PRUEBA")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(ThresholdTheme.accentSage)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(ThresholdTheme.accentSage.opacity(0.14))
                        )
                }
            }
        }
        .padding(.top, 8)
    }

    private var cardStack: some View {
        VStack(spacing: 16) {
            TicketCard {
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        HStack(spacing: 7) {
                            Circle()
                                .fill(statusColor)
                                .frame(width: 7, height: 7)
                            Text(statusLabel)
                                .font(ThresholdTheme.microLabelFont())
                                .tracking(1.4)
                                .foregroundStyle(statusColor)
                        }

                        Spacer()

                        Text(session.appName)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(ThresholdTheme.inkSecondary)
                    }
                    .padding(.bottom, 24)

                    Text(String(format: "%02d", snapshot.remainingSeconds))
                        .font(ThresholdTheme.countdownFont())
                        .monospacedDigit()
                        .foregroundStyle(ThresholdTheme.inkPrimary)
                        .contentTransition(.numericText(countsDown: true))
                        .padding(.bottom, 18)

                    progressBar
                        .padding(.bottom, 24)

                    Text(promptText)
                        .font(ThresholdTheme.promptFont())
                        .lineSpacing(4)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(ThresholdTheme.inkPrimary.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 270)
                }
            } bottom: {
                Button("No entrar") {
                    router.handleCancel()
                }
                .buttonStyle(SagePrimaryButtonStyle())
                .disabled(router.isActionLocked)
            }

            Button {
                Task {
                    await router.handleEnter()
                }
            } label: {
                Text(enterButtonLabel)
            }
            .buttonStyle(OchreGhostButtonStyle(isEnabled: snapshot.isReady && !router.isActionLocked))
            .disabled(!snapshot.isReady || router.isActionLocked)
        }
        .frame(maxHeight: .infinity)
    }

    private var progressBar: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(ThresholdTheme.borderHairline)
                Capsule()
                    .fill(statusColor)
                    .frame(width: max(0, proxy.size.width * snapshot.progress))
                    .animation(.linear(duration: 0.12), value: snapshot.progress)
            }
        }
        .frame(maxWidth: 220, maxHeight: 3)
        .accessibilityHidden(true)
    }

    private var footer: some View {
        Text("Una pausa breve antes de decidir.")
            .font(.system(size: 12.5))
            .foregroundStyle(ThresholdTheme.inkMuted)
            .multilineTextAlignment(.center)
            .padding(.bottom, 4)
    }

    private var statusColor: Color {
        snapshot.isReady ? ThresholdTheme.accentOchre : ThresholdTheme.accentTerracotta
    }

    private var statusLabel: String {
        snapshot.isReady
            ? "PASS · \(session.passMinutes) min"
            : "HOLD · \(session.holdSeconds) s"
    }

    private var promptText: String {
        snapshot.isReady
            ? "Listo. ¿Seguís queriendo entrar?"
            : "¿Realmente necesitás abrir \(session.appName) ahora?"
    }

    private var enterButtonLabel: String {
        snapshot.isReady
            ? "Entrar a \(session.appName) (\(session.passMinutes) min) →"
            : "Esperá \(snapshot.remainingSeconds)s para entrar"
    }
}
