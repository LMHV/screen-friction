import SwiftUI

public struct PauseView: View {
    public let session: PauseSession
    public let router: FrictionRouter

    public init(session: PauseSession, router: FrictionRouter = .shared) {
        self.session = session
        self.router = router
    }

    public var body: some View {
        let _ = router.configRevision
        let config = router.currentConfig()
        let guidedBreathingEnabled = config.guidedBreathingEnabled
        let resolvedStyle = config.breathingStyle.resolved(for: session.id)

        switch session.mode {
        case let .hardBlocked(context):
            if case .cooldown = context.reason {
                TimelineView(.periodic(from: .now, by: 1.0)) { timeline in
                    HardBlockedContentView(
                        session: session,
                        context: context,
                        now: timeline.date,
                        router: router
                    )
                }
            } else {
                HardBlockedContentView(
                    session: session,
                    context: context,
                    now: Date(),
                    router: router
                )
            }
        case .normal, .emergency:
            TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
                let snapshot = CountdownModel.snapshot(
                    startedAt: session.startedAt,
                    now: timeline.date,
                    durationSeconds: session.holdSeconds
                )
                PauseCountdownContentView(
                    session: session,
                    snapshot: snapshot,
                    now: timeline.date,
                    guidedBreathingEnabled: guidedBreathingEnabled,
                    breathingStyle: resolvedStyle,
                    router: router
                )
            }
        }
    }
}

private struct HardBlockedContentView: View {
    let session: PauseSession
    let context: BlockedContext
    let now: Date
    let router: FrictionRouter

    private var cooldownRemainingSeconds: Int? {
        guard case let .cooldown(until) = context.reason else { return nil }
        return max(0, Int(ceil(until.timeIntervalSince(now))))
    }

    private var isCooldownFinished: Bool {
        if let rem = cooldownRemainingSeconds {
            return rem == 0
        }
        return false
    }

    private var statusTint: Color {
        switch context.reason {
        case .cooldown:
            return isCooldownFinished ? ThresholdTheme.accentSage : ThresholdTheme.accentOchre
        case .schedule, .appDailyCap, .groupDailyCap:
            return ThresholdTheme.accentTerracotta
        }
    }

    private var headerStatusTag: String {
        switch context.reason {
        case .cooldown:
            return isCooldownFinished ? "DISPONIBLE" : "ENFRIAMIENTO"
        case .schedule, .appDailyCap, .groupDailyCap:
            return "BLOQUEADO"
        }
    }

    var body: some View {
        ZStack {
            ThresholdBackdrop()

            GeometryReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        VStack(spacing: 14) {
                            ThresholdEmblem(isBreathing: false, size: 72)

                            HStack(spacing: 8) {
                                Text("\(session.appName.uppercased()) · \(headerStatusTag)")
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

                        Spacer(minLength: 0)

                        VStack(spacing: 16) {
                            TicketCard {
                                VStack(spacing: 18) {
                                    HStack(spacing: 12) {
                                        HStack(spacing: 7) {
                                            Circle()
                                                .fill(statusTint)
                                                .frame(width: 7, height: 7)
                                            Text(headerStatusTag)
                                                .font(ThresholdTheme.microLabelFont())
                                                .tracking(1.4)
                                                .foregroundStyle(statusTint)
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
                                        .foregroundStyle(statusTint)
                                        .padding(.top, 8)
                                        .accessibilityHidden(true)

                                    Text(headline)
                                        .font(ThresholdTheme.headingFont())
                                        .multilineTextAlignment(.center)
                                        .foregroundStyle(ThresholdTheme.inkPrimary)
                                        .fixedSize(horizontal: false, vertical: true)

                                    if let rem = cooldownRemainingSeconds, rem > 0 {
                                        Text(ThresholdFormatting.remainingClock(seconds: rem))
                                            .font(.system(size: 46, weight: .regular, design: .serif))
                                            .monospacedDigit()
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                            .foregroundStyle(ThresholdTheme.accentOchre)
                                    }

                                    Text(detailMessage)
                                        .font(.system(size: 15))
                                        .multilineTextAlignment(.center)
                                        .foregroundStyle(ThresholdTheme.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(.bottom, 6)
                                }
                            } bottom: {
                                Button(isCooldownFinished ? "Cerrar" : "No entrar") {
                                    router.handleCancel()
                                }
                                .buttonStyle(SagePrimaryButtonStyle())
                                .disabled(router.isActionLocked)
                            }
                        }

                        Spacer(minLength: 0)

                        Text(footerText)
                            .font(.system(size: 12.5))
                            .foregroundStyle(ThresholdTheme.inkMuted)
                            .multilineTextAlignment(.center)
                            .padding(.bottom, 4)
                    }
                    .frame(maxWidth: 440)
                    .frame(minHeight: proxy.size.height)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    private var iconName: String {
        switch context.reason {
        case .schedule: return "clock.badge.xmark"
        case .appDailyCap, .groupDailyCap: return "hand.raised"
        case .cooldown: return isCooldownFinished ? "checkmark.circle" : "timer"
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
        case .cooldown:
            return isCooldownFinished ? "Enfriamiento finalizado" : "En enfriamiento"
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
        case let .cooldown(until):
            if isCooldownFinished {
                return "Terminó el tiempo de descanso. Podés volver a abrir \(session.appName) cuando quieras."
            }
            return "Descanso entre ingresos activo. Disponible a las \(ThresholdFormatting.timeOfDay(until))."
        }
    }

    private var footerText: String {
        if case .cooldown = context.reason {
            return "Un descanso entre ingresos corta el impulso automático."
        }
        return "Tus límites te cuidan cuando más cuesta frenar."
    }
}

private struct PauseCountdownContentView: View {
    let session: PauseSession
    let snapshot: CountdownSnapshot
    let now: Date
    let guidedBreathingEnabled: Bool
    let breathingStyle: BreathingAnimationStyle
    let router: FrictionRouter

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let breathing = BreathingModel.snapshot(
            startedAt: session.startedAt,
            now: now,
            durationSeconds: session.holdSeconds
        )

        ZStack {
            ThresholdBackdrop()

            GeometryReader { proxy in
                let sphereHeight: CGFloat = proxy.size.height < 730 ? 168 : 208

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        centeredTopHeader

                        if guidedBreathingEnabled {
                            VStack(spacing: 6) {
                                centeredBreathingCue(breathing: breathing)

                                KineticBreathingCanvasView(
                                    style: breathingStyle,
                                    startedAt: session.startedAt,
                                    holdSeconds: session.holdSeconds,
                                    isEmergency: session.isEmergency,
                                    isCompactPreview: false
                                )
                                .frame(maxWidth: .infinity)
                                .frame(height: sphereHeight)
                            }
                        } else {
                            ThresholdEmblem(isBreathing: false, size: 72)
                                .padding(.vertical, 16)
                        }

                        Spacer(minLength: 0)
                        cardStack
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: 440)
                    .frame(minHeight: proxy.size.height)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .onAppear {
            syncBreathingHaptics(for: scenePhase)
        }
        .onDisappear {
            router.handleBreathingSessionDisappear(sessionID: session.id)
        }
        .onChange(of: scenePhase, initial: false) { _, newPhase in
            syncBreathingHaptics(for: newPhase)
        }
        .onChange(of: guidedBreathingEnabled, initial: false) { _, _ in
            syncBreathingHaptics(for: scenePhase)
        }
        .onChange(of: snapshot.isReady, initial: true) { _, isReady in
            if isReady, scenePhase == .active {
                router.handleReadyReached()
            }
        }
        .onChange(of: breathing.phaseIndex, initial: false) { _, newPhaseIndex in
            guard scenePhase == .active, guidedBreathingEnabled, !snapshot.isReady, !breathing.isComplete else {
                return
            }
            router.handleBreathingPhaseChanged(
                sessionID: session.id,
                phaseIndex: newPhaseIndex,
                phase: breathing.phase
            )
        }
    }

    private func syncBreathingHaptics(for phase: ScenePhase) {
        guard phase == .active else {
            router.handleBreathingSessionInactive(sessionID: session.id)
            return
        }
        if snapshot.isReady {
            router.handleReadyReached()
            return
        }
        guard guidedBreathingEnabled else {
            router.handleBreathingSessionInactive(sessionID: session.id)
            return
        }
        let currentNow = Date()
        let elapsed = max(0, currentNow.timeIntervalSince(session.startedAt))
        let currentBreath = BreathingModel.snapshot(
            startedAt: session.startedAt,
            now: currentNow,
            durationSeconds: session.holdSeconds
        )
        router.handleBreathingSessionActive(sessionID: session.id, elapsedSeconds: elapsed)
        if !currentBreath.isComplete {
            router.handleBreathingPhaseChanged(
                sessionID: session.id,
                phaseIndex: currentBreath.phaseIndex,
                phase: currentBreath.phase
            )
        }
    }

    private var centeredTopHeader: some View {
        HStack(spacing: 8) {
            Text("\(session.appName.uppercased()) · \(headerModeLabel)")
                .font(ThresholdTheme.microLabelFont())
                .tracking(1.8)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(ThresholdTheme.inkSecondary)

            if session.isPreview {
                ThresholdPill("PRUEBA", tint: ThresholdTheme.accentSage)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.top, 4)
    }

    private func centeredBreathingCue(breathing: BreathingSnapshot) -> some View {
        let isBreathActive = !snapshot.isReady && !breathing.isComplete
        let cueLabel = isBreathActive ? breathing.phase.label : "Listo"
        let cueAccessibility = isBreathActive ? breathing.phase.accessibilityCue : "Pausa completada"

        return Text(cueLabel)
            .font(.system(size: 20, weight: .regular, design: .serif))
            .tracking(0.4)
            .lineLimit(1)
            .foregroundStyle(isBreathActive ? ThresholdTheme.inkPrimary : ThresholdTheme.accentOchre)
            .contentTransition(.opacity)
            .frame(height: 26, alignment: .center)
            .frame(maxWidth: .infinity, alignment: .center)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: cueLabel)
            .accessibilityLabel(cueAccessibility)
    }

    private var cardStack: some View {
        VStack(spacing: 14) {
            TicketCard {
                VStack(spacing: 0) {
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
                        .padding(.bottom, 14)
                    }

                    Text(ThresholdFormatting.countdownDisplay(seconds: snapshot.remainingSeconds))
                        .font(.system(size: 66, weight: .regular, design: .serif))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .foregroundStyle(ThresholdTheme.inkPrimary)
                        .padding(.bottom, 14)

                    progressBar
                        .padding(.bottom, 18)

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
        if snapshot.isReady {
            return ThresholdTheme.accentOchre
        }
        return session.isEmergency ? ThresholdTheme.accentTerracotta : ThresholdTheme.accentSage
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
        return "Esperar para entrar"
    }
}
