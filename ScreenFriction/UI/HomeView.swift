import SwiftUI

public struct HomeView: View {
    public let router: FrictionRouter

    public init(router: FrictionRouter = .shared) {
        self.router = router
    }

    public var body: some View {
        let _ = router.passesRevision
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let passes = router.activePasses(at: context.date)
            ZStack {
                ThresholdBackdrop()

                VStack(spacing: 24) {
                    header
                    ticketSection(passes: passes, now: context.date)
                    footer
                }
                .frame(maxWidth: 440, maxHeight: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            ThresholdEmblem(isBreathing: false, size: 72)

            Text("SCREEN FRICTION")
                .font(ThresholdTheme.microLabelFont())
                .tracking(2.2)
                .foregroundStyle(ThresholdTheme.inkSecondary)
        }
        .padding(.top, 8)
    }

    private func ticketSection(passes: [ActivePass], now: Date) -> some View {
        VStack(spacing: 16) {
            TicketCard {
                VStack(spacing: 18) {
                    HStack {
                        HStack(spacing: 7) {
                            Circle()
                                .fill(passes.isEmpty ? ThresholdTheme.inkMuted : ThresholdTheme.accentOchre)
                                .frame(width: 7, height: 7)
                            Text("PASES ACTIVOS")
                                .font(ThresholdTheme.microLabelFont())
                                .tracking(1.4)
                                .foregroundStyle(
                                    passes.isEmpty ? ThresholdTheme.inkSecondary : ThresholdTheme.accentOchre
                                )
                        }
                        Spacer()
                        Text("\(passes.count)")
                            .font(.system(size: 13, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(ThresholdTheme.inkSecondary)
                    }

                    if passes.isEmpty {
                        VStack(spacing: 8) {
                            Text("Sin pases activos")
                                .font(ThresholdTheme.promptFont())
                                .foregroundStyle(ThresholdTheme.inkPrimary.opacity(0.92))

                            Text("Abrí una app protegida para activar la pausa.")
                                .font(.system(size: 13.5))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.vertical, 18)
                    } else {
                        VStack(spacing: 10) {
                            ForEach(passes) { pass in
                                passRow(pass: pass, now: now)
                            }
                        }
                    }
                }
            } bottom: {
                Button("Probar pausa") {
                    router.startPause(appName: AppNameSanitizer.defaultAppName, isPreview: true)
                }
                .buttonStyle(SagePrimaryButtonStyle())
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func passRow(pass: ActivePass, now: Date) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(pass.displayName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ThresholdTheme.inkPrimary)

                Text(formattedRemaining(until: pass.expiresAt, from: now))
                    .font(.system(size: 12.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(ThresholdTheme.accentOchre)
            }

            Spacer()

            Button("Revocar") {
                router.revokePass(key: pass.passKey)
            }
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(ThresholdTheme.accentTerracotta)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(ThresholdTheme.accentTerracotta.opacity(0.12))
            )
            .overlay(
                Capsule()
                    .stroke(ThresholdTheme.accentTerracotta.opacity(0.32), lineWidth: 1)
            )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ThresholdTheme.bgCardElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(ThresholdTheme.borderHairline, lineWidth: 1)
        )
    }

    private var footer: some View {
        Text("Atajos activa la pausa al abrir una app.")
            .font(.system(size: 12.5))
            .foregroundStyle(ThresholdTheme.inkMuted)
            .multilineTextAlignment(.center)
            .padding(.bottom, 4)
    }

    private func formattedRemaining(until expiresAt: Date, from now: Date) -> String {
        let remaining = max(0, Int(ceil(expiresAt.timeIntervalSince(now))))
        let minutes = remaining / 60
        let seconds = remaining % 60
        return String(format: "%02d:%02d restantes", minutes, seconds)
    }
}
