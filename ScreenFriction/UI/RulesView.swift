import SwiftUI
import UIKit

public struct RulesView: View {
    public let router: FrictionRouter

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var activeSheet: ActiveSheet?
    @State private var notificationStatus: NotificationAuthState = .notDetermined
    @State private var showResetConfirmAlert: Bool = false
    @State private var showResetBlockedAlert: Bool = false

    private enum ActiveSheet: Identifiable {
        case addApp
        case editApp(AppRule)
        case addGroup
        case editGroup(AppGroup)
        case addSchedule
        case editSchedule(ProtectedSchedule)
        case editDefaults
        case editSettingsLock

        var id: String {
            switch self {
            case .addApp: return "addApp"
            case let .editApp(rule): return "editApp-\(rule.id.uuidString)"
            case .addGroup: return "addGroup"
            case let .editGroup(group): return "editGroup-\(group.id.uuidString)"
            case .addSchedule: return "addSchedule"
            case let .editSchedule(schedule): return "editSchedule-\(schedule.id.uuidString)"
            case .editDefaults: return "editDefaults"
            case .editSettingsLock: return "editSettingsLock"
            }
        }
    }

    public init(router: FrictionRouter = .shared) {
        self.router = router
    }

    public var body: some View {
        let _ = router.configRevision
        let _ = router.metricsRevision
        let config = router.currentConfig()
        let todayCounts = router.todayEntriesByPassKey()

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
                            rulesContent(
                                config: config,
                                todayCounts: todayCounts,
                                lockState: lockState,
                                now: context.date
                            )
                        }
                    } else {
                        rulesContent(
                            config: config,
                            todayCounts: todayCounts,
                            lockState: .disabled,
                            now: Date()
                        )
                    }
                }
            }
            .navigationTitle("Reglas")
            .navigationBarTitleDisplayMode(.large)
            .task {
                notificationStatus = await router.notificationAuthStatus()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    Task {
                        notificationStatus = await router.notificationAuthStatus()
                    }
                }
            }
            .sheet(item: $activeSheet) { sheet in
                sheetContent(for: sheet, config: router.currentConfig())
            }
            .alert("¿Restablecer datos?", isPresented: $showResetConfirmAlert) {
                Button("Cancelar", role: .cancel) {}
                Button("Borrar datos", role: .destructive) {
                    if !router.resetStoredActivityData() {
                        showResetBlockedAlert = true
                    }
                }
            } message: {
                Text("Se borrará todo el historial de métricas y se revocarán los pases activos. Tus apps, grupos, horarios y configuración quedan intactos.")
            }
            .alert("Configuración bloqueada", isPresented: $showResetBlockedAlert) {
                Button("Entendido", role: .cancel) {}
            } message: {
                Text("El bloqueo se activó antes de restablecer los datos.")
            }
        }
    }

    // MARK: - Sections

    private func rulesContent(
        config: ScreenFrictionConfig,
        todayCounts: [String: Int],
        lockState: SettingsLockState,
        now: Date
    ) -> some View {
        let canModify = lockState.isModificationAllowed
        return VStack(spacing: 26) {
            settingsLockSection(config: config, lockState: lockState, now: now)
            appsSection(config: config, todayCounts: todayCounts, canModify: canModify)
            groupsSection(config: config, todayCounts: todayCounts, canModify: canModify)
            schedulesSection(config: config, canModify: canModify)
            defaultsAndAlertsSection(config: config, canModify: canModify)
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
                        }
                    }
                    .buttonStyle(.plain)

                case let .locked(nextScheduledWindow, pendingUnlockAt):
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.accentTerracotta)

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

                            if notificationStatus != .authorized {
                                Text("Activá las notificaciones abajo si querés aviso cuando termine la espera.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(ThresholdTheme.inkSecondary)
                            }
                        }

                        Text("Podés seguir agregando apps, grupos y horarios nuevos.")
                            .font(.system(size: 12))
                            .foregroundStyle(ThresholdTheme.inkSecondary)
                    }

                case .cooldownReady:
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "hourglass.bottomhalf.filled")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.accentOchre)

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
                        }
                        .buttonStyle(.plain)
                    }

                case let .unlocked(reason):
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "lock.open.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.accentSage)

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

    private func appsSection(
        config: ScreenFrictionConfig,
        todayCounts: [String: Int],
        canModify: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ThresholdSectionHeader("Apps protegidas", actionTitle: "+ Agregar") {
                activeSheet = .addApp
            }

            if config.apps.isEmpty {
                ThresholdCardSurface {
                    Text("Todavía no agregaste apps. Tocá + Agregar para configurar tu primera regla.")
                        .font(.system(size: 14))
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                }
            } else {
                VStack(spacing: 10) {
                    ForEach(config.apps) { app in
                        appRow(
                            app: app,
                            groups: config.groups,
                            usedToday: todayCounts[app.passKey] ?? 0,
                            canModify: canModify
                        )
                    }
                }
            }
        }
    }

    private func appRow(
        app: AppRule,
        groups: [AppGroup],
        usedToday: Int,
        canModify: Bool
    ) -> some View {
        let groupName = app.groupID.flatMap { gid in groups.first(where: { $0.id == gid })?.name }

        return ThresholdCardSurface {
            HStack(spacing: 12) {
                Button {
                    guard canModify else { return }
                    activeSheet = .editApp(app)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(app.displayName)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(app.isEnabled ? ThresholdTheme.inkPrimary : ThresholdTheme.inkMuted)

                            if let limit = app.dailyEntryLimit {
                                let atCap = usedToday >= limit
                                ThresholdPill(
                                    "\(usedToday)/\(limit) hoy",
                                    tint: atCap ? ThresholdTheme.accentTerracotta : ThresholdTheme.accentOchre
                                )
                            }
                        }

                        Text(appSubtitle(app: app, groupName: groupName))
                            .font(.system(size: 12.5))
                            .foregroundStyle(ThresholdTheme.inkSecondary)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: canModify ? "chevron.right" : "lock.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(ThresholdTheme.inkMuted)
                }
                .buttonStyle(.plain)
                .disabled(!canModify)

                Toggle("", isOn: Binding(
                    get: { app.isEnabled },
                    set: { newVal in
                        guard canModify else { return }
                        var updated = app
                        updated.isEnabled = newVal
                        router.saveApp(updated)
                    }
                ))
                .labelsHidden()
                .tint(ThresholdTheme.accentSage)
                .disabled(!canModify)
                .opacity(canModify ? 1.0 : 0.45)
            }
        }
        .conditionalContextMenu(enabled: canModify) {
            Button {
                activeSheet = .editApp(app)
            } label: {
                Label("Editar", systemImage: "pencil")
            }
            Button(role: .destructive) {
                router.deleteApp(id: app.id)
            } label: {
                Label("Eliminar regla", systemImage: "trash")
            }
        }
    }

    private func appSubtitle(app: AppRule, groupName: String?) -> String {
        let norm = app.normalized()
        var parts: [String] = [ThresholdFormatting.durationSeconds(norm.baseHoldSeconds)]
        if norm.progressiveStepSeconds > 0 {
            parts[0] += " (+\(ThresholdFormatting.durationSeconds(norm.progressiveStepSeconds)))"
        }
        parts.append("pase \(norm.passMinutes)m")
        if norm.overtimeAlertEnabled {
            parts.append("aviso \(norm.overtimeAlertMinutes)m")
        }
        if let groupName {
            parts.append(groupName)
        }
        return parts.joined(separator: " · ")
    }

    private func groupsSection(
        config: ScreenFrictionConfig,
        todayCounts: [String: Int],
        canModify: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ThresholdSectionHeader("Grupos compartidos", actionTitle: "+ Nuevo") {
                activeSheet = .addGroup
            }

            if config.groups.isEmpty {
                ThresholdCardSurface {
                    Text("Agrupá varias apps (ej. Redes) para compartir un mismo cupo diario de ingresos.")
                        .font(.system(size: 14))
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                }
            } else {
                VStack(spacing: 10) {
                    ForEach(config.groups) { group in
                        let members = config.apps.filter { $0.groupID == group.id }
                        let used = members.reduce(0) { $0 + (todayCounts[$1.passKey] ?? 0) }

                        ThresholdCardSurface {
                            Button {
                                guard canModify else { return }
                                activeSheet = .editGroup(group)
                            } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack(spacing: 8) {
                                            Text(group.name)
                                                .font(.system(size: 16, weight: .semibold))
                                                .foregroundStyle(group.isEnabled ? ThresholdTheme.inkPrimary : ThresholdTheme.inkMuted)

                                            ThresholdPill(
                                                "\(used)/\(group.dailyEntryLimit) hoy",
                                                tint: used >= group.dailyEntryLimit
                                                    ? ThresholdTheme.accentTerracotta
                                                    : ThresholdTheme.accentOchre
                                            )
                                        }

                                        let memberText = members.isEmpty
                                            ? "Sin apps asignadas"
                                            : members.map(\.displayName).joined(separator: ", ")
                                        Text(memberText)
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(ThresholdTheme.inkSecondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Image(systemName: canModify ? "chevron.right" : "lock.fill")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(ThresholdTheme.inkMuted)
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(!canModify)
                        }
                        .conditionalContextMenu(enabled: canModify) {
                            Button {
                                activeSheet = .editGroup(group)
                            } label: {
                                Label("Editar", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                router.deleteGroup(id: group.id)
                            } label: {
                                Label("Eliminar grupo", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }

    private func schedulesSection(
        config: ScreenFrictionConfig,
        canModify: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ThresholdSectionHeader("Horarios protegidos", actionTitle: "+ Nuevo") {
                activeSheet = .addSchedule
            }

            if config.schedules.isEmpty {
                ThresholdCardSurface {
                    Text("Definí franjas como Trabajo o Noche para bloquear apps o exigir una pausa más larga.")
                        .font(.system(size: 14))
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                }
            } else {
                VStack(spacing: 10) {
                    ForEach(config.schedules) { schedule in
                        ThresholdCardSurface {
                            HStack(spacing: 12) {
                                Button {
                                    guard canModify else { return }
                                    activeSheet = .editSchedule(schedule)
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack(spacing: 8) {
                                            Text(schedule.name)
                                                .font(.system(size: 16, weight: .semibold))
                                                .foregroundStyle(schedule.isEnabled ? ThresholdTheme.inkPrimary : ThresholdTheme.inkMuted)

                                            ThresholdPill(
                                                scheduleEnforcementLabel(schedule.enforcement),
                                                tint: schedule.enforcement == .hardBlock
                                                    ? ThresholdTheme.accentTerracotta
                                                    : ThresholdTheme.accentOchre
                                            )
                                        }

                                        let timeSpan = schedule.startMinuteOfDay == schedule.endMinuteOfDay
                                            ? "Todo el día (24 h)"
                                            : "\(ThresholdFormatting.minuteOfDay(schedule.startMinuteOfDay)) – \(ThresholdFormatting.minuteOfDay(schedule.endMinuteOfDay))"
                                        let days = ThresholdFormatting.weekdaySummary(schedule.weekdays)
                                        Text("\(timeSpan) · \(days)")
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(ThresholdTheme.inkSecondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    Image(systemName: canModify ? "chevron.right" : "lock.fill")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(ThresholdTheme.inkMuted)
                                }
                                .buttonStyle(.plain)
                                .disabled(!canModify)

                                Toggle("", isOn: Binding(
                                    get: { schedule.isEnabled },
                                    set: { newVal in
                                        guard canModify else { return }
                                        var updated = schedule
                                        updated.isEnabled = newVal
                                        router.saveSchedule(updated)
                                    }
                                ))
                                .labelsHidden()
                                .tint(ThresholdTheme.accentSage)
                                .disabled(!canModify)
                                .opacity(canModify ? 1.0 : 0.45)
                            }
                        }
                        .conditionalContextMenu(enabled: canModify) {
                            Button {
                                activeSheet = .editSchedule(schedule)
                            } label: {
                                Label("Editar", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                router.deleteSchedule(id: schedule.id)
                            } label: {
                                Label("Eliminar horario", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }

    private func defaultsAndAlertsSection(
        config: ScreenFrictionConfig,
        canModify: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ThresholdSectionHeader(
                "Herramientas",
                actionTitle: canModify ? "Editar defaults" : nil
            ) {
                activeSheet = .editDefaults
            }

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

                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Notificaciones locales")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.inkPrimary)
                            Text("Necesarias para avisos de tiempo y espera cumplida.")
                                .font(.system(size: 12.5))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                        }
                        Spacer()
                        notificationBadge
                    }

                    if notificationStatus == .notDetermined {
                        Button("Permitir notificaciones") {
                            Task {
                                _ = await router.requestNotificationPermission()
                                notificationStatus = await router.notificationAuthStatus()
                            }
                        }
                        .buttonStyle(SagePrimaryButtonStyle())
                    } else if notificationStatus == .denied {
                        Button("Abrir Ajustes de iOS") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        }
                        .buttonStyle(OchreGhostButtonStyle(isEnabled: true))
                    }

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

                    Divider()
                        .overlay(ThresholdTheme.borderHairline)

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
                            Text("Borra métricas y pases activos. Tus reglas quedan intactas.")
                                .font(.system(size: 12))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                        }

                        Spacer(minLength: 8)

                        Button {
                            guard canModify else { return }
                            showResetConfirmAlert = true
                        } label: {
                            HStack(spacing: 5) {
                                if !canModify {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 11, weight: .semibold))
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

    @ViewBuilder
    private var notificationBadge: some View {
        switch notificationStatus {
        case .authorized:
            ThresholdPill("Activas", tint: ThresholdTheme.accentSage)
        case .notDetermined:
            ThresholdPill("Sin permiso", tint: ThresholdTheme.accentOchre)
        case .denied:
            ThresholdPill("Bloqueadas", tint: ThresholdTheme.accentTerracotta)
        }
    }

    private func scheduleEnforcementLabel(_ enforcement: ScheduleEnforcement) -> String {
        switch enforcement {
        case .hardBlock:
            return "Bloqueo"
        case let .strictHold(seconds):
            return "Pausa \(ThresholdFormatting.durationSeconds(seconds))"
        }
    }

    // MARK: - Sheet Routing

    @ViewBuilder
    private func sheetContent(for sheet: ActiveSheet, config: ScreenFrictionConfig) -> some View {
        switch sheet {
        case .addApp:
            AppRuleEditorView(
                existingRule: nil,
                defaults: config.defaults,
                existingPassKeys: Set(config.apps.map(\.passKey)),
                groups: config.groups,
                isSettingsLocked: !router.canModifyExistingRules(),
                appearance: config.appearance,
                onSave: { router.saveApp($0) }
            )
        case let .editApp(rule):
            AppRuleEditorView(
                existingRule: rule,
                defaults: config.defaults,
                existingPassKeys: Set(config.apps.map(\.passKey)),
                groups: config.groups,
                appearance: config.appearance,
                onSave: { router.saveApp($0) },
                onDelete: { router.deleteApp(id: $0) }
            )
        case .addGroup:
            GroupEditorView(
                existingGroup: nil,
                availableApps: config.apps,
                isSettingsLocked: !router.canModifyExistingRules(),
                appearance: config.appearance,
                onSave: { group, members in
                    if !router.canModifyExistingRules() {
                        let currentApps = router.currentConfig().apps
                        let includesGrouped = members.contains { id in
                            currentApps.first(where: { $0.id == id })?.groupID != nil
                        }
                        if includesGrouped {
                            return false
                        }
                    }
                    return router.saveGroup(group, memberAppIDs: members)
                }
            )
        case let .editGroup(group):
            GroupEditorView(
                existingGroup: group,
                availableApps: config.apps,
                isSettingsLocked: false,
                appearance: config.appearance,
                onSave: { updated, members in router.saveGroup(updated, memberAppIDs: members) },
                onDelete: { router.deleteGroup(id: $0) }
            )
        case .addSchedule:
            ScheduleEditorView(
                existingSchedule: nil,
                apps: config.apps,
                groups: config.groups,
                appearance: config.appearance,
                onSave: { router.saveSchedule($0) }
            )
        case let .editSchedule(schedule):
            ScheduleEditorView(
                existingSchedule: schedule,
                apps: config.apps,
                groups: config.groups,
                appearance: config.appearance,
                onSave: { router.saveSchedule($0) },
                onDelete: { router.deleteSchedule(id: $0) }
            )
        case .editDefaults:
            GlobalDefaultsEditorSheet(defaults: config.defaults, appearance: config.appearance) { updated in
                router.saveDefaults(updated)
            }
        case .editSettingsLock:
            SettingsLockEditorView(initialLock: config.settingsLock, appearance: config.appearance) { updated in
                router.saveSettingsLock(updated)
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func conditionalContextMenu<MenuItems: View>(
        enabled: Bool,
        @ViewBuilder menuItems: () -> MenuItems
    ) -> some View {
        if enabled {
            self.contextMenu(menuItems: menuItems)
        } else {
            self
        }
    }
}

private struct GlobalDefaultsEditorSheet: View {
    private let appearance: AppAppearance
    private let onSave: (GlobalRuleDefaults) -> Bool

    @Environment(\.dismiss) private var dismiss

    @State private var baseHoldSeconds: Int
    @State private var progressiveStepSeconds: Int
    @State private var maxHoldSeconds: Int
    @State private var passMinutes: Int
    @State private var hasDailyLimit: Bool
    @State private var dailyEntryLimit: Int
    @State private var isEmergencyOnCap: Bool
    @State private var emergencyHoldSeconds: Int
    @State private var overtimeAlertEnabled: Bool
    @State private var overtimeAlertMinutes: Int
    @State private var autoRegisterUnknownApps: Bool
    @State private var showLockedRejectionAlert: Bool = false

    init(
        defaults: GlobalRuleDefaults,
        appearance: AppAppearance = .system,
        onSave: @escaping (GlobalRuleDefaults) -> Bool
    ) {
        self.appearance = appearance
        self.onSave = onSave
        let norm = defaults.normalized()
        let isEmergency: Bool
        let emergencySec: Int
        switch norm.capBehavior {
        case .hardBlock:
            isEmergency = false
            emergencySec = CapBehavior.defaultEmergencySeconds
        case let .emergencyHold(seconds):
            isEmergency = true
            emergencySec = seconds
        }

        _baseHoldSeconds = State(initialValue: norm.baseHoldSeconds)
        _progressiveStepSeconds = State(initialValue: norm.progressiveStepSeconds)
        _maxHoldSeconds = State(initialValue: norm.maxHoldSeconds)
        _passMinutes = State(initialValue: norm.passMinutes)
        _hasDailyLimit = State(initialValue: norm.dailyEntryLimit != nil)
        _dailyEntryLimit = State(initialValue: norm.dailyEntryLimit ?? 3)
        _isEmergencyOnCap = State(initialValue: isEmergency)
        _emergencyHoldSeconds = State(initialValue: emergencySec)
        _overtimeAlertEnabled = State(initialValue: norm.overtimeAlertEnabled)
        _overtimeAlertMinutes = State(initialValue: norm.overtimeAlertMinutes)
        _autoRegisterUnknownApps = State(initialValue: norm.autoRegisterUnknownApps)
    }

    private var maxHoldStops: [Int] {
        let base = min(120, max(1, baseHoldSeconds))
        let firstMultiple = ((base / 5) + 1) * 5
        return [base] + Array(stride(from: firstMultiple, through: 600, by: 5))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                ThresholdTheme.bgCanvas.ignoresSafeArea()

                Form {
                    Section("Pausa por defecto") {
                        ThresholdSliderRow(
                            title: "Pausa base",
                            valueText: ThresholdFormatting.durationSeconds(baseHoldSeconds),
                            value: $baseHoldSeconds,
                            in: 1...120,
                            step: 1
                        )
                        ThresholdSliderRow(
                            title: "Incremento por ingreso",
                            valueText: progressiveStepSeconds == 0
                                ? "Sin incremento"
                                : "+\(ThresholdFormatting.durationSeconds(progressiveStepSeconds))",
                            value: $progressiveStepSeconds,
                            in: 0...300,
                            step: 5
                        )
                        ThresholdStopSliderRow(
                            title: "Tope máximo de pausa",
                            valueText: ThresholdFormatting.durationSeconds(maxHoldSeconds),
                            value: $maxHoldSeconds,
                            stops: maxHoldStops
                        )
                        ThresholdSliderRow(
                            title: "Duración del pase",
                            valueText: "\(passMinutes) min",
                            value: $passMinutes,
                            in: 1...60,
                            step: 1
                        )
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    Section("Cupo por defecto") {
                        Toggle("Limitar ingresos por día", isOn: $hasDailyLimit)
                            .tint(ThresholdTheme.accentSage)

                        if hasDailyLimit {
                            ThresholdSliderRow(
                                title: "Máximo diario",
                                valueText: "\(dailyEntryLimit) \(dailyEntryLimit == 1 ? "ingreso" : "ingresos")",
                                value: $dailyEntryLimit,
                                in: 1...100,
                                step: 1
                            )
                            Picker("Al agotar cupo", selection: $isEmergencyOnCap) {
                                Text("Bloqueo total").tag(false)
                                Text("Emergencia").tag(true)
                            }
                            if isEmergencyOnCap {
                                ThresholdSliderRow(
                                    title: "Espera de emergencia",
                                    valueText: ThresholdFormatting.durationSeconds(emergencyHoldSeconds),
                                    value: $emergencyHoldSeconds,
                                    in: 10...600,
                                    step: 5
                                )
                            }
                        }
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    Section("Aviso local por defecto") {
                        Toggle("Aviso tras X minutos", isOn: $overtimeAlertEnabled)
                            .tint(ThresholdTheme.accentSage)
                        if overtimeAlertEnabled {
                            ThresholdSliderRow(
                                title: "Avisar después de",
                                valueText: "\(overtimeAlertMinutes) min",
                                value: $overtimeAlertMinutes,
                                in: 1...60,
                                step: 1
                            )
                        }
                    }
                    .listRowBackground(ThresholdTheme.bgCard)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Defaults globales")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        let cap: CapBehavior = isEmergencyOnCap
                            ? .emergencyHold(seconds: emergencyHoldSeconds)
                            : .hardBlock
                        let saved = GlobalRuleDefaults(
                            baseHoldSeconds: baseHoldSeconds,
                            progressiveStepSeconds: progressiveStepSeconds,
                            maxHoldSeconds: max(baseHoldSeconds, maxHoldSeconds),
                            passMinutes: passMinutes,
                            dailyEntryLimit: hasDailyLimit ? dailyEntryLimit : nil,
                            capBehavior: cap,
                            overtimeAlertEnabled: overtimeAlertEnabled,
                            overtimeAlertMinutes: overtimeAlertMinutes,
                            autoRegisterUnknownApps: autoRegisterUnknownApps
                        ).normalized()
                        if onSave(saved) {
                            dismiss()
                        } else {
                            showLockedRejectionAlert = true
                        }
                    }
                    .foregroundStyle(ThresholdTheme.accentSage)
                }
            }
            .alert("Configuración bloqueada", isPresented: $showLockedRejectionAlert) {
                Button("Entendido", role: .cancel) {}
            } message: {
                Text("El bloqueo se activó antes de guardar tus cambios.")
            }
            .onChange(of: baseHoldSeconds) { _, newValue in
                if maxHoldSeconds < newValue {
                    maxHoldSeconds = newValue
                }
            }
        }
        .preferredColorScheme(appearance.colorScheme)
    }
}
