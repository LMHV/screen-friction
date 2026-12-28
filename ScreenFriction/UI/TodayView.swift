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
        let streak = router.streakSummary()

        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let passes = router.activePasses(at: context.date)
            let cooldowns = router.activeCooldowns(at: context.date)
            let activeSchedules = PolicyEngine.activeSchedules(in: config, at: context.date)

            ZStack {
                ThresholdBackdrop()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        header(activeSchedules: activeSchedules)
                        passesTicket(passes: passes, now: context.date)
                        if !cooldowns.isEmpty {
                            cooldownsCard(cooldowns: cooldowns, now: context.date)
                        }
                        todayCountersCard(
                            resisted: today.resisted,
                            entered: today.entered,
                            currentStreakDays: streak.currentStreakDays
                        )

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
                let scheduleLabel = activeSchedules.count == 1
                    ? "Horario activo · \(activeSchedules[0].name)"
                    : "Horarios activos · \(activeSchedules.count)"
                ThresholdPill(scheduleLabel, tint: ThresholdTheme.accentTerracotta, allowsTruncation: true)
            }
        }
        .padding(.top, 4)
    }

    private func passesTicket(passes: [ActivePass], now: Date) -> some View {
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
            let revokeLabel = passes.count > 1 ? "Revocar todos (\(passes.count))" : "Revocar todos"
            Button(revokeLabel) {
                router.revokeAllPasses()
            }
            .buttonStyle(TerracottaActionButtonStyle(isEnabled: !passes.isEmpty))
            .disabled(passes.isEmpty)
        }
    }

    private func cooldownsCard(cooldowns: [ActiveCooldown], now: Date) -> some View {
        ThresholdCardSurface {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(ThresholdTheme.accentOchre)
                            .frame(width: 7, height: 7)
                        Text("EN ENFRIAMIENTO")
                            .font(ThresholdTheme.microLabelFont())
                            .tracking(1.4)
                            .foregroundStyle(ThresholdTheme.accentOchre)
                    }
                    Spacer()
                    Text("\(cooldowns.count)")
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                }

                VStack(spacing: 10) {
                    ForEach(cooldowns) { cooldown in
                        cooldownRow(cooldown: cooldown, now: now)
                    }
                }
            }
        }
    }

    private func cooldownRow(cooldown: ActiveCooldown, now: Date) -> some View {
        let remaining = max(0, Int(ceil(cooldown.endsAt.timeIntervalSince(now))))
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(cooldown.displayName)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .foregroundStyle(ThresholdTheme.inkPrimary)

                Text("\(ThresholdFormatting.remainingClock(seconds: remaining)) restantes")
                    .font(.system(size: 12.5, weight: .medium))
                    .monospacedDigit()
                    .lineLimit(1)
                    .foregroundStyle(ThresholdTheme.accentOchre)
            }

            Spacer(minLength: 8)

            ThresholdPill(
                "Hasta \(ThresholdFormatting.timeOfDay(cooldown.endsAt))",
                tint: ThresholdTheme.inkSecondary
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

    private func todayCountersCard(
        resisted: Int,
        entered: Int,
        currentStreakDays: Int
    ) -> some View {
        ThresholdCardSurface {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text("RESUMEN DE HOY")
                        .font(ThresholdTheme.microLabelFont())
                        .tracking(1.4)
                        .foregroundStyle(ThresholdTheme.inkSecondary)

                    Spacer(minLength: 8)

                    if currentStreakDays > 0 {
                        let label = currentStreakDays == 1
                            ? "Racha · 1 día"
                            : "Racha · \(currentStreakDays) días"
                        ThresholdPill(label, tint: ThresholdTheme.accentSage)
                    }
                }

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
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .foregroundStyle(ThresholdTheme.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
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
                    .lineLimit(1)
                    .foregroundStyle(ThresholdTheme.inkPrimary)

                Text(formattedRemaining(until: pass.expiresAt, from: now))
                    .font(.system(size: 12.5, weight: .medium))
                    .monospacedDigit()
                    .lineLimit(1)
                    .foregroundStyle(ThresholdTheme.accentOchre)
            }

            Spacer(minLength: 8)

            Button("Revocar") {
                router.revokePass(key: pass.passKey)
            }
            .font(.system(size: 12.5, weight: .semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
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
