import SwiftUI
import UIKit

public struct SettingsView: View {
    public let router: FrictionRouter

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var activeSheet: ActiveSheet?
    @State private var notificationDiagnostics = NotificationDiagnostics(authState: .notDetermined)
    @State private var testNotificationFeedback: String?
    @State private var testFeedbackToken = UUID()
    @State private var hapticDiagnosticFeedback: String?
    @State private var hapticFeedbackTint: Color = ThresholdTheme.accentSage
    @State private var hapticFeedbackToken = UUID()
    @State private var previewEpoch = Date()
    @State private var isSettingsVisible = false
    @State private var activeResetAlert: ResetAlert?
    @State private var foregroundRefreshRevision = 0

    private enum ResetAlert: Equatable {
        case confirm
        case blocked
    }

    private enum ActiveSheet: Identifiable {
        case editSettingsLock
        case editDefaults

        var id: String {
            switch self {
            case .editSettingsLock: return "editSettingsLock"
            case .editDefaults: return "editDefaults"
            }
        }
    }

    public init(router: FrictionRouter = .shared) {
        self.router = router
    }

    public var body: some View {
        let _ = router.configRevision
        let _ = router.metricsRevision
        let _ = foregroundRefreshRevision
        let config = router.currentConfig()
        let lastAutoCloseAt = router.lastAutoCloseReceivedAt()

        NavigationStack {
            ZStack {
                ThresholdBackdrop()

                ScrollView(showsIndicators: false) {
                    if config.settingsLock.isEnabled {
                        TimelineView(.periodic(from: .now, by: 1.0)) { context in
                            let lockState = SettingsLockEngine.state(
                                for: config.settingsLock,
                                at: context.date
                            )
                            settingsContent(
                                config: config,
                                lockState: lockState,
                                now: context.date,
                                lastAutoCloseAt: lastAutoCloseAt
                            )
                        }
                    } else {
                        settingsContent(
                            config: config,
                            lockState: .disabled,
                            now: Date(),
                            lastAutoCloseAt: lastAutoCloseAt
                        )
                    }
                }
            }
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.large)
            .task {
                notificationDiagnostics = await router.notificationDiagnostics()
            }
            .onAppear {
                isSettingsVisible = true
            }
            .onDisappear {
                isSettingsVisible = false
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    foregroundRefreshRevision += 1
                    Task {
                        notificationDiagnostics = await router.notificationDiagnostics()
                    }
                } else {
                    testNotificationFeedback = nil
                    hapticDiagnosticFeedback = nil
                }
            }
            .sheet(item: $activeSheet) { sheet in
                sheetContent(for: sheet, config: router.currentConfig())
            }
            .alert(
                activeResetAlert == .confirm ? "¿Restablecer datos?" : "Configuración bloqueada",
                isPresented: Binding(
                    get: { activeResetAlert != nil },
                    set: { isPresented in
                        if !isPresented {
                            activeResetAlert = nil
                        }
                    }
                ),
                presenting: activeResetAlert
            ) { alert in
                switch alert {
                case .confirm:
                    Button("Cancelar", role: .cancel) {}
                    Button("Borrar datos", role: .destructive) {
                        if !router.resetStoredActivityData() {
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(150))
                                activeResetAlert = .blocked
                            }
                        }
                    }
                case .blocked:
                    Button("Entendido", role: .cancel) {}
                }
            } message: { alert in
                switch alert {
                case .confirm:
                    Text("Se borrará todo el historial de métricas y se limpiarán los pases y enfriamientos activos. Tus apps, grupos, horarios y configuración quedan intactos.")
                case .blocked:
                    Text("El bloqueo se activó antes de restablecer los datos.")
                }
            }
        }
    }

    // MARK: - Sections

    private func settingsContent(
        config: ScreenFrictionConfig,
        lockState: SettingsLockState,
        now: Date,
        lastAutoCloseAt: Date?
    ) -> some View {
        let canModify = lockState.isModificationAllowed
        return VStack(spacing: 26) {
            settingsLockSection(config: config, lockState: lockState, now: now)
            defaultsSection(config: config, canModify: canModify)
            preferencesSection(config: config, lastAutoCloseAt: lastAutoCloseAt, now: now)
            toolsSection(config: config, canModify: canModify)
            versionFooter
        }
        .frame(maxWidth: 440)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
    }

    private func settingsLockSection(
        config: ScreenFrictionConfig,
        lockState: SettingsLockState,
        now: Date
    ) -> some View {
        let lock = config.settingsLock.normalized()

        return VStack(alignment: .leading, spacing: 12) {
            ThresholdSectionHeader(
                "Bloqueo de configuración",
                actionTitle: lockState.isModificationAllowed ? "Configurar" : nil
            ) {
                guard lockState.isModificationAllowed else { return }
                activeSheet = .editSettingsLock
            }

            ThresholdCardSurface {
                switch lockState {
                case .disabled:
                    Button {
                        activeSheet = .editSettingsLock
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "lock.open")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 3) {
                                Text("Modo estricto desactivado")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(ThresholdTheme.inkPrimary)
                                Text("Bloqueá cambios por ventana semanal o tiempo de espera.")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(ThresholdTheme.inkSecondary)
                                    .multilineTextAlignment(.leading)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.inkMuted)
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                case let .locked(nextScheduledWindow, pendingUnlockAt):
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.accentTerracotta)
                                .accessibilityHidden(true)

                            Text("Edición bloqueada")
                                .font(.system(size: 15.5, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.inkPrimary)

                            Spacer()

                            ThresholdPill("Bloqueado", tint: ThresholdTheme.accentTerracotta)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            if let nextScheduledWindow {
                                Text("Próxima ventana: \(SettingsLockFormatting.nextWindow(nextScheduledWindow, now: now))")
                                    .font(.system(size: 13))
                                    .foregroundStyle(ThresholdTheme.inkPrimary)
                            }
                            if let pendingUnlockAt {
                                Text("Disponible en \(SettingsLockFormatting.countdown(pendingUnlockAt.timeIntervalSince(now)))")
                                    .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(ThresholdTheme.accentOchre)
                            } else if lock.supportsCooldown {
                                Text("Espera configurada: \(SettingsLockFormatting.durationMinutes(lock.cooldownDelayMinutes))")
                                    .font(.system(size: 13))
                                    .foregroundStyle(ThresholdTheme.inkSecondary)
                            }
                        }

                        if lock.supportsCooldown {
                            if pendingUnlockAt == nil {
                                Button("Solicitar edición (\(SettingsLockFormatting.durationMinutes(lock.cooldownDelayMinutes)))") {
                                    Task {
                                        await router.requestSettingsUnlock()
                                    }
                                }
                                .buttonStyle(OchreGhostButtonStyle(isEnabled: true))
                            } else {
                                Button("Cancelar solicitud") {
                                    router.cancelPendingSettingsUnlock()
                                }
                                .buttonStyle(OchreGhostButtonStyle(isEnabled: true))
                            }

                            if notificationDiagnostics.authState != .authorized {
                                Text("Activá las notificaciones más abajo si querés aviso cuando termine la espera.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(ThresholdTheme.inkSecondary)
                            }
                        }

                        Text("Podés seguir agregando apps, grupos y horarios nuevos en Reglas.")
                            .font(.system(size: 12))
                            .foregroundStyle(ThresholdTheme.inkSecondary)
                    }

                case .cooldownReady:
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "hourglass.bottomhalf.filled")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.accentOchre)
                                .accessibilityHidden(true)

                            Text("Espera cumplida")
                                .font(.system(size: 15.5, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.inkPrimary)

                            Spacer()

                            ThresholdPill("Listo", tint: ThresholdTheme.accentOchre)
                        }

                        Text("Activá el desbloqueo cuando quieras editar tus reglas existentes.")
                            .font(.system(size: 13))
                            .foregroundStyle(ThresholdTheme.inkSecondary)

                        Button("Desbloquear ahora (\(lock.unlockWindowMinutes) min)") {
                            router.activateCooldownUnlock()
                        }
                        .buttonStyle(SagePrimaryButtonStyle())

                        Button {
                            router.cancelPendingSettingsUnlock()
                        } label: {
                            Text("Cancelar solicitud")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                case let .unlocked(reason):
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "lock.open.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.accentSage)
                                .accessibilityHidden(true)

                            Text("Edición habilitada")
                                .font(.system(size: 15.5, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.inkPrimary)

                            Spacer()

                            ThresholdPill("Abierto", tint: ThresholdTheme.accentSage)
                        }

                        switch reason {
                        case let .scheduledWindow(endsAt):
                            if let endsAt {
                                Text("Ventana semanal activa hasta las \(SettingsLockFormatting.timeOfDay(endsAt)) (\(SettingsLockFormatting.countdown(endsAt.timeIntervalSince(now)))).")
                                    .font(.system(size: 13).monospacedDigit())
                                    .foregroundStyle(ThresholdTheme.inkSecondary)
                            } else {
                                Text("Ventana semanal de 24 horas activa.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(ThresholdTheme.inkSecondary)
                            }
                        case let .cooldownWindow(until):
                            Text("Desbloqueo temporal · quedan \(SettingsLockFormatting.countdown(until.timeIntervalSince(now)))")
                                .font(.system(size: 13.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(ThresholdTheme.accentSage)

                            Button("Bloquear ahora") {
                                router.lockSettingsNow()
                            }
                            .buttonStyle(OchreGhostButtonStyle(isEnabled: true))
                        }
                    }
                }
            }
        }
    }

    private func defaultsSection(
        config: ScreenFrictionConfig,
        canModify: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ThresholdSectionHeader(
                "Defaults globales",
                actionTitle: canModify ? "Editar" : nil
            ) {
                guard canModify else { return }
                activeSheet = .editDefaults
            }

            ThresholdCardSurface {
                VStack(alignment: .leading, spacing: 14) {
                    Button {
                        guard canModify else { return }
                        activeSheet = .editDefaults
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Valores para apps nuevas")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(canModify ? ThresholdTheme.inkPrimary : ThresholdTheme.inkMuted)
                                Text(ThresholdFormatting.defaultsSummary(for: config.defaults))
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(ThresholdTheme.inkSecondary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Image(systemName: canModify ? "chevron.right" : "lock.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.inkMuted)
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canModify)
                    .accessibilityHint(
                        canModify
                            ? "Abre el editor de defaults globales."
                            : "Bloqueado por Modo estricto."
                    )

                    Divider()
                        .overlay(ThresholdTheme.borderHairline)

                    Toggle(isOn: Binding(
                        get: { config.defaults.autoRegisterUnknownApps },
                        set: { newVal in
                            guard canModify else { return }
                            var updated = config.defaults
                            updated.autoRegisterUnknownApps = newVal
                            router.saveDefaults(updated)
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Auto-registrar apps nuevas")
                                .font(.system(size: 14.5, weight: .medium))
                                .foregroundStyle(ThresholdTheme.inkPrimary)
                            Text("Agrega automáticamente apps nuevas que dispare Atajos usando tus defaults.")
                                .font(.system(size: 12))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                        }
                    }
                    .tint(ThresholdTheme.accentSage)
                    .disabled(!canModify)
                    .opacity(canModify ? 1.0 : 0.45)
                }
            }
        }
    }

    private func preferencesSection(
        config: ScreenFrictionConfig,
        lastAutoCloseAt: Date?,
        now: Date
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ThresholdSectionHeader("Preferencias")

            ThresholdCardSurface {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Apariencia")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(ThresholdTheme.inkPrimary)

                        Picker("Apariencia", selection: Binding(
                            get: { config.appearance },
                            set: { newAppearance in
                                router.saveAppearance(newAppearance)
                            }
                        )) {
                            ForEach(AppAppearance.allCases) { option in
                                Text(option.label).tag(option)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    Divider()
                        .overlay(ThresholdTheme.borderHairline)

                    Toggle(isOn: Binding(
                        get: { config.guidedBreathingEnabled },
                        set: { enabled in
                            router.saveGuidedBreathingEnabled(enabled)
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Respiración guiada y hápticos")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.inkPrimary)
                            Text("Esfera 3D fluida (4–2–4 s) y onda táctil continua durante cada pausa.")
                                .font(.system(size: 12))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(ThresholdTheme.accentSage)

                    if config.guidedBreathingEnabled {
                        breathingStylePicker(selectedStyle: config.breathingStyle)
                    }

                    ThresholdSliderRow(
                        title: "Intensidad de vibración",
                        valueText: config.hapticIntensityPercent == 0
                            ? "Apagada"
                            : "\(config.hapticIntensityPercent)%",
                        value: Binding(
                            get: { config.hapticIntensityPercent },
                            set: { newVal in
                                hapticFeedbackToken = UUID()
                                hapticDiagnosticFeedback = nil
                                router.saveHapticIntensityPercent(newVal)
                            }
                        ),
                        in: 0...100,
                        step: 5,
                        tint: config.hapticIntensityPercent == 0
                            ? ThresholdTheme.accentOchre
                            : ThresholdTheme.accentSage,
                        onEditingChanged: { editing in
                            if !editing {
                                router.playHapticLevelPreview()
                            }
                        }
                    )

                    VStack(alignment: .leading, spacing: 8) {
                        Button("Probar háptico") {
                            let token = UUID()
                            hapticFeedbackToken = token
                            let currentPercent = router.currentConfig().hapticIntensityPercent
                            let result = router.runHapticDiagnosticPulse()
                            if result.isMutedByUser {
                                hapticFeedbackTint = ThresholdTheme.accentOchre
                                hapticDiagnosticFeedback = "La vibración está en 0% (Apagada). Subí el slider de intensidad para probarla."
                            } else if result.coreHapticsSucceeded {
                                if result.isLowPowerModeEnabled {
                                    hapticFeedbackTint = ThresholdTheme.accentOchre
                                    hapticDiagnosticFeedback = "Onda háptica enviada al \(currentPercent)% (CoreHaptics). Tenés Ahorro de batería activo: iOS puede atenuar la vibración."
                                } else {
                                    hapticFeedbackTint = ThresholdTheme.accentSage
                                    hapticDiagnosticFeedback = "Onda háptica enviada al \(currentPercent)% (CoreHaptics). Si no la sentís, revisá Ajustes de iOS → Accesibilidad → Tocar → Vibración."
                                }
                            } else if !result.supportsCoreHaptics {
                                hapticFeedbackTint = ThresholdTheme.accentOchre
                                hapticDiagnosticFeedback = "Este dispositivo no reporta soporte de CoreHaptics (se intentó vibración estándar)."
                            } else {
                                hapticFeedbackTint = ThresholdTheme.accentTerracotta
                                let detail = result.errorSummary ?? "error desconocido"
                                hapticDiagnosticFeedback = "No se pudo iniciar CoreHaptics (\(detail)). Desactivá Ahorro de batería o revisá Ajustes de iOS → Accesibilidad → Tocar → Vibración."
                            }
                            Task { @MainActor in
                                try? await Task.sleep(for: .seconds(8))
                                if hapticFeedbackToken == token {
                                    hapticDiagnosticFeedback = nil
                                }
                            }
                        }
                        .buttonStyle(OchreGhostButtonStyle(isEnabled: true))

                        if let hapticDiagnosticFeedback {
                            Text(hapticDiagnosticFeedback)
                                .font(.system(size: 12))
                                .foregroundStyle(hapticFeedbackTint)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Divider()
                        .overlay(ThresholdTheme.borderHairline)

                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Notificaciones locales")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.inkPrimary)
                            Text("Avisos de tiempo en app y espera cumplida.")
                                .font(.system(size: 12.5))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                        }
                        Spacer(minLength: 8)
                        notificationBadge
                    }

                    if notificationDiagnostics.authState == .notDetermined {
                        Button("Permitir notificaciones") {
                            Task {
                                _ = await router.requestNotificationPermission()
                                notificationDiagnostics = await router.notificationDiagnostics()
                            }
                        }
                        .buttonStyle(SagePrimaryButtonStyle())
                    } else if notificationDiagnostics.authState == .denied {
                        Button("Abrir Ajustes de iOS") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                                openURL(url)
                            }
                        }
                        .buttonStyle(OchreGhostButtonStyle(isEnabled: true))
                    } else {
                        Toggle(isOn: Binding(
                            get: { config.repeatOvertimeAlerts },
                            set: { enabled in
                                router.saveRepeatOvertimeAlerts(enabled)
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Avisos insistentes")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(ThresholdTheme.inkPrimary)
                                Text("Repite hasta 3 recordatorios (+3, +6 y +9 min) mientras sigas adentro.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(ThresholdTheme.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(ThresholdTheme.accentSage)

                        autoCloseStatusCard(lastAutoCloseAt: lastAutoCloseAt, now: now)

                        if !notificationDiagnostics.isOptimalForVisibility {
                            notificationVisibilityGuide
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Button("Probar aviso en 3 s") {
                                let token = UUID()
                                testFeedbackToken = token
                                Task {
                                    let sent = await router.sendTestNotification(afterSeconds: 3)
                                    let bannersOff = !notificationDiagnostics.bannersEnabled
                                        || notificationDiagnostics.bannerStyle == .none
                                    if sent {
                                        testNotificationFeedback = bannersOff
                                            ? "Aviso programado en 3 s (activá «Tiras» en Ajustes de iOS para verlo encima)."
                                            : "Aviso programado: en 3 s aparece arriba de la pantalla."
                                    } else {
                                        testNotificationFeedback = "No se pudo programar el aviso."
                                    }
                                    try? await Task.sleep(for: .seconds(6))
                                    if testFeedbackToken == token {
                                        testNotificationFeedback = nil
                                    }
                                }
                            }
                            .buttonStyle(OchreGhostButtonStyle(isEnabled: true))

                            if let testNotificationFeedback {
                                Text(testNotificationFeedback)
                                    .font(.system(size: 12))
                                    .foregroundStyle(ThresholdTheme.accentSage)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
    }

    private func toolsSection(
        config: ScreenFrictionConfig,
        canModify: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ThresholdSectionHeader("Herramientas")

            ThresholdCardSurface {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Probar pantalla de pausa")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.inkPrimary)
                            Text("Simulá la pausa sin consumir cupos ni otorgar pases.")
                                .font(.system(size: 12))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                        }

                        previewPauseControl(apps: config.apps)
                    }

                    Divider()
                        .overlay(ThresholdTheme.borderHairline)

                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Restablecer datos")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(canModify ? ThresholdTheme.inkPrimary : ThresholdTheme.inkMuted)
                            Text("Borra métricas, pases y enfriamientos activos. Tus reglas quedan intactas.")
                                .font(.system(size: 12))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                            if !canModify {
                                Text("Disponible durante la ventana de edición del Modo estricto.")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(ThresholdTheme.accentOchre)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        Spacer(minLength: 8)

                        Button {
                            guard canModify else { return }
                            activeResetAlert = .confirm
                        } label: {
                            HStack(spacing: 5) {
                                if !canModify {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 11, weight: .semibold))
                                        .accessibilityHidden(true)
                                }
                                Text("Restablecer")
                                    .font(.system(size: 13, weight: .semibold))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .foregroundStyle(canModify ? ThresholdTheme.accentTerracotta : ThresholdTheme.inkMuted)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(
                                        canModify
                                            ? ThresholdTheme.accentTerracotta.opacity(0.12)
                                            : ThresholdTheme.bgCardElevated
                                    )
                            )
                            .overlay(
                                Capsule()
                                    .stroke(
                                        canModify
                                            ? ThresholdTheme.accentTerracotta.opacity(0.32)
                                            : ThresholdTheme.borderHairline,
                                        lineWidth: 1
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(!canModify)
                        .accessibilityLabel("Restablecer datos")
                        .accessibilityHint(
                            canModify
                                ? "Borra métricas y pases activos sin afectar tus reglas."
                                : "Bloqueado por Modo estricto."
                        )
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func previewPauseControl(apps: [AppRule]) -> some View {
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
                        .accessibilityHidden(true)
                }
                .font(.system(size: 15.5, weight: .semibold))
                .foregroundStyle(ThresholdTheme.accentSageInk)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(ThresholdTheme.accentSage)
                )
            }
        }
    }

    private func breathingStylePicker(selectedStyle: BreathingAnimationStyle) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                KineticBreathingCanvasView(
                    style: selectedStyle,
                    startedAt: previewEpoch,
                    holdSeconds: nil,
                    isEmergency: false,
                    isCompactPreview: true,
                    isPaused: !isSettingsVisible || activeSheet != nil || activeResetAlert != nil || scenePhase != .active
                )
                .frame(width: 72, height: 72)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(ThresholdTheme.bgCanvas)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(ThresholdTheme.borderHairline, lineWidth: 1)
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text("Animación · \(selectedStyle.label)")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(ThresholdTheme.inkPrimary)

                    Text(selectedStyle.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BreathingAnimationStyle.allCases) { option in
                        let isSelected = option == selectedStyle
                        Button {
                            router.saveBreathingStyle(option)
                            previewEpoch = Date()
                        } label: {
                            Text(option.label)
                                .font(.system(size: 12.5, weight: .semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .foregroundStyle(
                                    isSelected
                                        ? ThresholdTheme.accentSageInk
                                        : ThresholdTheme.inkPrimary
                                )
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .frame(minHeight: 36)
                                .background(
                                    Capsule()
                                        .fill(
                                            isSelected
                                                ? ThresholdTheme.accentSage
                                                : ThresholdTheme.bgCardElevated
                                        )
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(
                                            isSelected
                                                ? ThresholdTheme.accentSage
                                                : ThresholdTheme.borderHairline,
                                            lineWidth: 1
                                        )
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private var notificationBadge: some View {
        switch notificationDiagnostics.authState {
        case .notDetermined:
            ThresholdPill("Sin permiso", tint: ThresholdTheme.accentOchre)
        case .denied:
            ThresholdPill("Bloqueadas", tint: ThresholdTheme.accentTerracotta)
        case .authorized:
            if !notificationDiagnostics.bannersEnabled || notificationDiagnostics.bannerStyle == .none {
                ThresholdPill("Sin tiras", tint: ThresholdTheme.accentTerracotta)
            } else if notificationDiagnostics.bannerStyle == .persistent {
                ThresholdPill("Tira fija", tint: ThresholdTheme.accentSage)
            } else if notificationDiagnostics.bannerStyle == .temporary {
                ThresholdPill("Temporal", tint: ThresholdTheme.accentOchre)
            } else {
                ThresholdPill("Activas", tint: ThresholdTheme.accentSage)
            }
        }
    }

    @ViewBuilder
    private func autoCloseStatusCard(lastAutoCloseAt: Date?, now: Date) -> some View {
        if let lastAutoCloseAt {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ThresholdTheme.accentSage)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Cierre automático activo")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(ThresholdTheme.inkPrimary)
                    Text("Último cierre detectado: \(ThresholdFormatting.recentTimestamp(lastAutoCloseAt, now: now)).")
                        .font(.system(size: 11.5))
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ThresholdTheme.accentSage.opacity(0.09))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(ThresholdTheme.accentSage.opacity(0.25), lineWidth: 1)
            )
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ThresholdTheme.accentOchre)
                        .accessibilityHidden(true)

                    Text("Cancelar avisos al salir")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ThresholdTheme.inkPrimary)
                }

                Text("Sin cierres detectados todavía. Creá en Atajos: Cuando [tus apps] se cierre → Ejecutar inmediatamente → End App Session (sin Get Current App).")
                    .font(.system(size: 12))
                    .foregroundStyle(ThresholdTheme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button("Abrir Atajos") {
                    if let url = URL(string: "shortcuts://") {
                        openURL(url)
                    }
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(ThresholdTheme.accentOchre)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ThresholdTheme.accentOchre.opacity(0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(ThresholdTheme.accentOchre.opacity(0.28), lineWidth: 1)
            )
        }
    }

    private var notificationVisibilityGuide: some View {
        let bannersOff = !notificationDiagnostics.bannersEnabled || notificationDiagnostics.bannerStyle == .none
        let tint = bannersOff ? ThresholdTheme.accentTerracotta : ThresholdTheme.accentOchre
        let title = bannersOff
            ? "Tiras desactivadas en iOS"
            : "Para que el aviso quede encima"
        let detail = bannersOff
            ? "Hoy el aviso solo va al Centro de notificaciones. Activá Tiras → Persistente en Ajustes → Notificaciones → ScreenFriction."
            : "En estilo Temporal el aviso desaparece solo o se silencia si tenés un Modo Concentración activo (como Sueño). Poné Estilo de tira → Persistente y agregá ScreenFriction a tus apps permitidas en Concentración."

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: bannersOff ? "exclamationmark.triangle.fill" : "bell.badge")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ThresholdTheme.inkPrimary)
            }

            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(ThresholdTheme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button("Abrir Ajustes de iOS") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    openURL(url)
                }
            }
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(tint)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(tint.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(tint.opacity(0.28), lineWidth: 1)
        )
    }

    // MARK: - Version Footer

    private var versionFooter: some View {
        Text(AppBuildInfo.current().displayLabel)
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundStyle(ThresholdTheme.inkMuted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
            .padding(.bottom, 12)
            .textSelection(.enabled)
    }

    // MARK: - Sheet Routing

    @ViewBuilder
    private func sheetContent(for sheet: ActiveSheet, config: ScreenFrictionConfig) -> some View {
        switch sheet {
        case .editSettingsLock:
            SettingsLockEditorView(initialLock: config.settingsLock, appearance: config.appearance) { updated in
                router.saveSettingsLock(updated)
            }
        case .editDefaults:
            GlobalDefaultsEditorView(defaults: config.defaults, appearance: config.appearance) { updated in
                router.saveDefaults(updated)
            }
        }
    }
}
