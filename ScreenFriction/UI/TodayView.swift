import SwiftUI

public struct TodayView: View {
    public let router: FrictionRouter

    public init(router: FrictionRouter = .shared) {
        self.router = router
    }

    public var body: some View {
        let _ = router.passesRevision
        let _ = router.configRevision
        let _ = router.metricsRevision

        let config = router.currentConfig()
        let today = router.todaySummary()

        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let passes = router.activePasses(at: context.date)
            let activeSchedules = PolicyEngine.activeSchedules(in: config, at: context.date)

            ZStack {
                ThresholdBackdrop()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        header(activeSchedules: activeSchedules)
                        passesTicket(passes: passes, now: context.date, apps: config.apps)
                        todayCountersCard(resisted: today.resisted, entered: today.entered)

                        Text("Atajos activa la pausa automáticamente al abrir tus apps protegidas.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(ThresholdTheme.inkMuted)
                            .multilineTextAlignment(.center)
                            .padding(.top, 4)
                    }
                    .frame(maxWidth: 440)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func header(activeSchedules: [ProtectedSchedule]) -> some View {
        VStack(spacing: 12) {
            ThresholdEmblem(isBreathing: false, size: 64)

            Text("SCREEN FRICTION")
                .font(ThresholdTheme.microLabelFont())
                .tracking(2.2)
                .foregroundStyle(ThresholdTheme.inkSecondary)

            if !activeSchedules.isEmpty {
                let names = activeSchedules.map(\.name).joined(separator: " · ")
                ThresholdPill("Horario activo · \(names)", tint: ThresholdTheme.accentTerracotta)
            }
        }
        .padding(.top, 4)
    }

    private func passesTicket(passes: [ActivePass], now: Date, apps: [AppRule]) -> some View {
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

                        Text("Abrí una app protegida para iniciar una pausa consciente.")
                            .font(.system(size: 13.5))
                            .foregroundStyle(ThresholdTheme.inkSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 14)
                } else {
                    VStack(spacing: 10) {
                        ForEach(passes) { pass in
                            passRow(pass: pass, now: now)
                        }
                    }
                }
            }
        } bottom: {
            previewControl(apps: apps)
        }
    }

    @ViewBuilder
    private func previewControl(apps: [AppRule]) -> some View {
        if apps.count <= 1 {
            let target = apps.first?.displayName ?? AppNameSanitizer.defaultAppName
            Button("Probar pausa (\(target))") {
                _ = router.startPreviewPause(for: target)
            }
            .buttonStyle(SagePrimaryButtonStyle())
        } else {
            Menu {
                ForEach(apps) { app in
                    Button(app.displayName) {
                        _ = router.startPreviewPause(for: app.displayName)
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text("Probar pausa")
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                }
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(ThresholdTheme.accentSageInk)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(ThresholdTheme.accentSage)
                )
            }
        }
    }

    private func todayCountersCard(resisted: Int, entered: Int) -> some View {
        ThresholdCardSurface {
            VStack(alignment: .leading, spacing: 14) {
                Text("RESUMEN DE HOY")
                    .font(ThresholdTheme.microLabelFont())
                    .tracking(1.4)
                    .foregroundStyle(ThresholdTheme.inkSecondary)

                HStack(spacing: 12) {
                    statTile(
                        value: "\(resisted)",
                        label: "Frenados",
                        tint: ThresholdTheme.accentSage
                    )
                    statTile(
                        value: "\(entered)",
                        label: "Ingresos",
                        tint: ThresholdTheme.accentOchre
                    )
                    let total = resisted + entered
                    let rateText = total > 0 ? "\(Int(round(Double(resisted) * 100.0 / Double(total))))%" : "—"
                    statTile(
                        value: rateText,
                        label: "Resistencia",
                        tint: ThresholdTheme.inkPrimary
                    )
                }
            }
        }
    }

    private func statTile(value: String, label: String, tint: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 26, weight: .regular, design: .serif))
                .monospacedDigit()
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(ThresholdTheme.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ThresholdTheme.bgCardElevated)
        )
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

    private func formattedRemaining(until expiresAt: Date, from now: Date) -> String {
        let remaining = max(0, Int(ceil(expiresAt.timeIntervalSince(now))))
        let minutes = remaining / 60
        let seconds = remaining % 60
        return String(format: "%02d:%02d restantes", minutes, seconds)
    }
}
