import SwiftUI

public struct PauseView: View {
    public let session: PauseSession
    public let router: FrictionRouter

    public init(session: PauseSession, router: FrictionRouter = .shared) {
        self.session = session
        self.router = router
    }

    public var body: some View {
        switch session.mode {
        case let .hardBlocked(context):
            HardBlockedContentView(session: session, context: context, router: router)
        case .normal, .emergency:
            TimelineView(.periodic(from: .now, by: 0.1)) { context in
                let snapshot = CountdownModel.snapshot(
                    startedAt: session.startedAt,
                    now: context.date,
                    durationSeconds: session.holdSeconds
                )
                PauseCountdownContentView(
                    session: session,
                    snapshot: snapshot,
                    router: router
                )
            }
        }
    }
}

private struct HardBlockedContentView: View {
    let session: PauseSession
    let context: BlockedContext
    let router: FrictionRouter

    var body: some View {
        ZStack {
            ThresholdBackdrop()

            VStack(spacing: 24) {
                VStack(spacing: 14) {
                    ThresholdEmblem(isBreathing: false, size: 72)

                    HStack(spacing: 8) {
                        Text("\(session.appName.uppercased()) · BLOQUEADO")
                            .font(ThresholdTheme.microLabelFont())
                            .tracking(2.0)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(ThresholdTheme.inkSecondary)

                        if session.isPreview {
                            ThresholdPill("PRUEBA", tint: ThresholdTheme.accentSage)
                        }
                    }
                }
                .padding(.top, 8)

                VStack(spacing: 16) {
                    TicketCard {
                        VStack(spacing: 18) {
                            HStack(spacing: 12) {
                                HStack(spacing: 7) {
                                    Circle()
                                        .fill(ThresholdTheme.accentTerracotta)
                                        .frame(width: 7, height: 7)
                                    Text("BLOQUEADO")
                                        .font(ThresholdTheme.microLabelFont())
                                        .tracking(1.4)
                                        .foregroundStyle(ThresholdTheme.accentTerracotta)
                                }

                                Spacer()

                                Text(session.appName)
                                    .font(.system(size: 13, weight: .medium))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .foregroundStyle(ThresholdTheme.inkSecondary)
                            }

                            Image(systemName: iconName)
                                .font(.system(size: 36, weight: .light))
                                .foregroundStyle(ThresholdTheme.accentTerracotta)
                                .padding(.top, 8)

                            Text(headline)
                                .font(ThresholdTheme.headingFont())
                                .multilineTextAlignment(.center)
                                .foregroundStyle(ThresholdTheme.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(detailMessage)
                                .font(.system(size: 15))
                                .multilineTextAlignment(.center)
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.bottom, 6)
                        }
                    } bottom: {
                        Button("No entrar") {
                            router.handleCancel()
                        }
                        .buttonStyle(SagePrimaryButtonStyle())
                        .disabled(router.isActionLocked)
                    }
                }
                .frame(maxHeight: .infinity)

                Text("Tus límites te cuidan cuando más cuesta frenar.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(ThresholdTheme.inkMuted)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 4)
            }
            .frame(maxWidth: 440, maxHeight: .infinity)
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
        }
    }

    private var iconName: String {
        switch context.reason {
        case .schedule: return "clock.badge.xmark"
        case .appDailyCap, .groupDailyCap: return "hand.raised"
        }
    }

    private var headline: String {
        switch context.reason {
        case let .schedule(name, _):
            return "Horario: \(name)"
        case let .appDailyCap(used, limit):
            return "Cupo diario alcanzado (\(used)/\(limit))"
        case let .groupDailyCap(groupName, used, limit):
            return "Cupo de \(groupName) alcanzado (\(used)/\(limit))"
        }
    }

    private var detailMessage: String {
        switch context.reason {
        case let .schedule(_, endsAtMinute):
            if let endsAt = endsAtMinute {
                return "Esta app está protegida ahora. Disponible a las \(ThresholdFormatting.minuteOfDay(endsAt))."
            }
            return "Esta app está protegida durante todo el día."
        case .appDailyCap, .groupDailyCap:
            return "Alcanzaste el límite de ingresos configurado para hoy. Volvés a tener cupo mañana."
        }
    }
}

private struct PauseCountdownContentView: View {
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
        .onChange(of: snapshot.isReady, initial: true) { _, isReady in
            if isReady {
                router.handleReadyReached()
            }
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            ThresholdEmblem(isBreathing: !snapshot.isReady, size: 72)

            HStack(spacing: 8) {
                Text("\(session.appName.uppercased()) · \(headerModeLabel)")
                    .font(ThresholdTheme.microLabelFont())
                    .tracking(2.0)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(ThresholdTheme.inkSecondary)

                if session.isPreview {
                    ThresholdPill("PRUEBA", tint: ThresholdTheme.accentSage)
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
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .foregroundStyle(statusColor)
                        }

                        Spacer(minLength: 8)

                        Text(session.appName)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .foregroundStyle(ThresholdTheme.inkSecondary)
                    }
                    .padding(.bottom, contextPills.isEmpty ? 24 : 14)

                    if !contextPills.isEmpty {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) {
                                ForEach(contextPills, id: \.0) { pill in
                                    ThresholdPill(pill.0, tint: pill.1)
                                }
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(contextPills, id: \.0) { pill in
                                        ThresholdPill(pill.0, tint: pill.1)
                                    }
                                }
                            }
                        }
                        .padding(.bottom, 18)
                    }

                    Text(ThresholdFormatting.countdownDisplay(seconds: snapshot.remainingSeconds))
                        .font(ThresholdTheme.countdownFont())
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .foregroundStyle(ThresholdTheme.inkPrimary)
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

    private var contextPills: [(String, Color)] {
        var result: [(String, Color)] = []
        if case let .emergency(capLabel) = session.mode {
            result.append((capLabel, ThresholdTheme.accentTerracotta))
        } else {
            if let limit = session.dailyEntryLimit {
                result.append(("Ingreso \(session.entriesUsedToday + 1) de \(limit)", ThresholdTheme.inkSecondary))
            }
            if let groupName = session.groupName,
               let glimit = session.groupDailyLimit,
               let gused = session.groupEntriesUsedToday
            {
                result.append(("\(groupName) \(gused + 1)/\(glimit)", ThresholdTheme.accentOchre))
            }
        }
        if let scheduleName = session.activeScheduleName {
            result.append(("Horario · \(scheduleName)", ThresholdTheme.accentTerracotta))
        }
        return result
    }

    private var headerModeLabel: String {
        if session.isEmergency {
            return "EMERGENCIA"
        }
        return snapshot.isReady ? "PASE" : "PAUSA"
    }

    private var statusColor: Color {
        snapshot.isReady ? ThresholdTheme.accentOchre : ThresholdTheme.accentTerracotta
    }

    private var statusLabel: String {
        let holdLabel = ThresholdFormatting.durationSeconds(session.holdSeconds)
        if session.isEmergency {
            return snapshot.isReady
                ? "EMERGENCIA · \(session.passMinutes) min"
                : "EMERGENCIA · \(holdLabel)"
        }
        return snapshot.isReady
            ? "PASS · \(session.passMinutes) min"
            : "HOLD · \(holdLabel)"
    }

    private var promptText: String {
        if session.isEmergency {
            return snapshot.isReady
                ? "Listo. ¿Usás un pase de emergencia?"
                : "Agotaste tu cupo de hoy. ¿Es realmente urgente entrar a \(session.appName)?"
        }
        return snapshot.isReady
            ? "Listo. ¿Seguís queriendo entrar?"
            : "¿Realmente necesitás abrir \(session.appName) ahora?"
    }

    private var enterButtonLabel: String {
        if snapshot.isReady {
            if session.isEmergency {
                return "Entrar de emergencia (\(session.passMinutes) min) →"
            }
            return "Entrar a \(session.appName) (\(session.passMinutes) min) →"
        }
        if snapshot.remainingSeconds >= 60 {
            let formatted = ThresholdFormatting.countdownDisplay(seconds: snapshot.remainingSeconds)
            return "Esperá \(formatted) para entrar"
        }
        return "Esperá \(snapshot.remainingSeconds) s para entrar"
    }
}
