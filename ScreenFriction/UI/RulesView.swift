import SwiftUI
import UIKit

public struct RulesView: View {
    public let router: FrictionRouter

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var activeSheet: ActiveSheet?
    @State private var notificationStatus: NotificationAuthState = .notDetermined

    private enum ActiveSheet: Identifiable {
        case addApp
        case editApp(AppRule)
        case addGroup
        case editGroup(AppGroup)
        case addSchedule
        case editSchedule(ProtectedSchedule)
        case editDefaults

        var id: String {
            switch self {
            case .addApp: return "addApp"
            case let .editApp(rule): return "editApp-\(rule.id.uuidString)"
            case .addGroup: return "addGroup"
            case let .editGroup(group): return "editGroup-\(group.id.uuidString)"
            case .addSchedule: return "addSchedule"
            case let .editSchedule(schedule): return "editSchedule-\(schedule.id.uuidString)"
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
        let config = router.currentConfig()
        let todayCounts = router.todayEntriesByPassKey()

        NavigationStack {
            ZStack {
                ThresholdBackdrop()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 26) {
                        appsSection(config: config, todayCounts: todayCounts)
                        groupsSection(config: config, todayCounts: todayCounts)
                        schedulesSection(config: config)
                        defaultsAndAlertsSection(config: config)
                    }
                    .frame(maxWidth: 440)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity)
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
        }
    }

    // MARK: - Sections

    private func appsSection(config: ScreenFrictionConfig, todayCounts: [String: Int]) -> some View {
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
                        appRow(app: app, groups: config.groups, usedToday: todayCounts[app.passKey] ?? 0)
                    }
                }
            }
        }
    }

    private func appRow(app: AppRule, groups: [AppGroup], usedToday: Int) -> some View {
        let groupName = app.groupID.flatMap { gid in groups.first(where: { $0.id == gid })?.name }

        return ThresholdCardSurface {
            HStack(spacing: 12) {
                Button {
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

                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(ThresholdTheme.inkMuted)
                }
                .buttonStyle(.plain)

                Toggle("", isOn: Binding(
                    get: { app.isEnabled },
                    set: { newVal in
                        var updated = app
                        updated.isEnabled = newVal
                        router.saveApp(updated)
                    }
                ))
                .labelsHidden()
                .tint(ThresholdTheme.accentSage)
            }
        }
        .contextMenu {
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
        var parts: [String] = ["\(app.baseHoldSeconds)s"]
        if app.progressiveStepSeconds > 0 {
            parts[0] += " (+\(app.progressiveStepSeconds)s)"
        }
        parts.append("pase \(app.passMinutes)m")
        if app.overtimeAlertEnabled {
            parts.append("aviso \(app.overtimeAlertMinutes)m")
        }
        if let groupName {
            parts.append(groupName)
        }
        return parts.joined(separator: " · ")
    }

    private func groupsSection(config: ScreenFrictionConfig, todayCounts: [String: Int]) -> some View {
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
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(ThresholdTheme.inkMuted)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        .contextMenu {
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

    private func schedulesSection(config: ScreenFrictionConfig) -> some View {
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

                                        let timeSpan = "\(ThresholdFormatting.minuteOfDay(schedule.startMinuteOfDay)) – \(ThresholdFormatting.minuteOfDay(schedule.endMinuteOfDay))"
                                        let days = ThresholdFormatting.weekdaySummary(schedule.weekdays)
                                        Text("\(timeSpan) · \(days)")
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(ThresholdTheme.inkSecondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(ThresholdTheme.inkMuted)
                                }
                                .buttonStyle(.plain)

                                Toggle("", isOn: Binding(
                                    get: { schedule.isEnabled },
                                    set: { newVal in
                                        var updated = schedule
                                        updated.isEnabled = newVal
                                        router.saveSchedule(updated)
                                    }
                                ))
                                .labelsHidden()
                                .tint(ThresholdTheme.accentSage)
                            }
                        }
                        .contextMenu {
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

    private func defaultsAndAlertsSection(config: ScreenFrictionConfig) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ThresholdSectionHeader("Defaults y avisos", actionTitle: "Editar defaults") {
                activeSheet = .editDefaults
            }

            ThresholdCardSurface {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Notificaciones locales")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(ThresholdTheme.inkPrimary)
                            Text("Necesarias para avisarte al superar X minutos.")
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
                }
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
            return "Pausa \(seconds)s"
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
                onSave: { router.saveApp($0) }
            )
        case let .editApp(rule):
            AppRuleEditorView(
                existingRule: rule,
                defaults: config.defaults,
                existingPassKeys: Set(config.apps.map(\.passKey)),
                groups: config.groups,
                onSave: { router.saveApp($0) },
                onDelete: { router.deleteApp(id: $0) }
            )
        case .addGroup:
            GroupEditorView(
                existingGroup: nil,
                availableApps: config.apps,
                onSave: { group, members in router.saveGroup(group, memberAppIDs: members) }
            )
        case let .editGroup(group):
            GroupEditorView(
                existingGroup: group,
                availableApps: config.apps,
                onSave: { updated, members in router.saveGroup(updated, memberAppIDs: members) },
                onDelete: { router.deleteGroup(id: $0) }
            )
        case .addSchedule:
            ScheduleEditorView(
                existingSchedule: nil,
                apps: config.apps,
                groups: config.groups,
                onSave: { router.saveSchedule($0) }
            )
        case let .editSchedule(schedule):
            ScheduleEditorView(
                existingSchedule: schedule,
                apps: config.apps,
                groups: config.groups,
                onSave: { router.saveSchedule($0) },
                onDelete: { router.deleteSchedule(id: $0) }
            )
        case .editDefaults:
            GlobalDefaultsEditorSheet(defaults: config.defaults) { updated in
                router.saveDefaults(updated)
            }
        }
    }
}

private struct GlobalDefaultsEditorSheet: View {
    private let onSave: (GlobalRuleDefaults) -> Void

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

    init(defaults: GlobalRuleDefaults, onSave: @escaping (GlobalRuleDefaults) -> Void) {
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

    var body: some View {
        NavigationStack {
            ZStack {
                ThresholdTheme.bgCanvas.ignoresSafeArea()

                Form {
                    Section("Pausa por defecto") {
                        Stepper("Pausa base: \(baseHoldSeconds) s", value: $baseHoldSeconds, in: 1...120)
                        Stepper("Incremento: +\(progressiveStepSeconds) s", value: $progressiveStepSeconds, in: 0...60, step: 5)
                        Stepper("Tope máximo: \(maxHoldSeconds) s", value: $maxHoldSeconds, in: baseHoldSeconds...180, step: 5)
                        Stepper("Duración del pase: \(passMinutes) min", value: $passMinutes, in: 1...120)
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    Section("Cupo por defecto") {
                        Toggle("Limitar ingresos por día", isOn: $hasDailyLimit)
                            .tint(ThresholdTheme.accentSage)

                        if hasDailyLimit {
                            Stepper("Máximo diario: \(dailyEntryLimit)", value: $dailyEntryLimit, in: 1...99)
                            Picker("Al agotar cupo", selection: $isEmergencyOnCap) {
                                Text("Bloqueo total").tag(false)
                                Text("Emergencia").tag(true)
                            }
                            if isEmergencyOnCap {
                                Stepper("Espera emergencia: \(emergencyHoldSeconds) s", value: $emergencyHoldSeconds, in: 10...180, step: 5)
                            }
                        }
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    Section("Aviso local por defecto") {
                        Toggle("Aviso tras X minutos", isOn: $overtimeAlertEnabled)
                            .tint(ThresholdTheme.accentSage)
                        if overtimeAlertEnabled {
                            Stepper("Avisar después de: \(overtimeAlertMinutes) min", value: $overtimeAlertMinutes, in: 1...120)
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
                        onSave(saved)
                        dismiss()
                    }
                    .foregroundStyle(ThresholdTheme.accentSage)
                }
            }
            .onChange(of: baseHoldSeconds) { _, newValue in
                if maxHoldSeconds < newValue {
                    maxHoldSeconds = newValue
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
