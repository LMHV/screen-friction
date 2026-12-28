import SwiftUI

public struct RulesView: View {
    public let router: FrictionRouter
    private let onOpenSettings: (() -> Void)?

    @State private var activeSheet: ActiveSheet?

    private enum ActiveSheet: Identifiable {
        case addApp
        case editApp(AppRule)
        case addGroup
        case editGroup(AppGroup)
        case addSchedule
        case editSchedule(ProtectedSchedule)

        var id: String {
            switch self {
            case .addApp: return "addApp"
            case let .editApp(rule): return "editApp-\(rule.id.uuidString)"
            case .addGroup: return "addGroup"
            case let .editGroup(group): return "editGroup-\(group.id.uuidString)"
            case .addSchedule: return "addSchedule"
            case let .editSchedule(schedule): return "editSchedule-\(schedule.id.uuidString)"
            }
        }
    }

    public init(
        router: FrictionRouter = .shared,
        onOpenSettings: (() -> Void)? = nil
    ) {
        self.router = router
        self.onOpenSettings = onOpenSettings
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
            .sheet(item: $activeSheet) { sheet in
                sheetContent(for: sheet, config: router.currentConfig())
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
            settingsLockBanner(lockState: lockState, now: now)
            appsSection(config: config, todayCounts: todayCounts, canModify: canModify)
            groupsSection(config: config, todayCounts: todayCounts, canModify: canModify)
            schedulesSection(config: config, canModify: canModify)
        }
        .frame(maxWidth: 440)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func settingsLockBanner(
        lockState: SettingsLockState,
        now: Date
    ) -> some View {
        switch lockState {
        case .disabled:
            EmptyView()

        case let .locked(nextScheduledWindow, pendingUnlockAt):
            let subtitle: String = {
                if let pendingUnlockAt {
                    return "Disponible en \(SettingsLockFormatting.countdown(pendingUnlockAt.timeIntervalSince(now)))"
                }
                if let nextScheduledWindow {
                    return "Próxima ventana: \(SettingsLockFormatting.nextWindow(nextScheduledWindow, now: now))"
                }
                return "Podés agregar reglas nuevas. Gestioná el bloqueo en Ajustes."
            }()
            lockBannerCard(
                icon: "lock.fill",
                tint: ThresholdTheme.accentTerracotta,
                title: "Edición bloqueada",
                pillText: "Bloqueado",
                subtitle: subtitle,
                subtitleTint: pendingUnlockAt != nil ? ThresholdTheme.accentOchre : ThresholdTheme.inkSecondary,
                monospacedSubtitle: pendingUnlockAt != nil
            )

        case .cooldownReady:
            lockBannerCard(
                icon: "hourglass.bottomhalf.filled",
                tint: ThresholdTheme.accentOchre,
                title: "Espera cumplida",
                pillText: "Listo",
                subtitle: "Tocá para activar el desbloqueo en Ajustes.",
                subtitleTint: ThresholdTheme.inkSecondary,
                monospacedSubtitle: false
            )

        case let .unlocked(reason):
            let subtitle: String = {
                switch reason {
                case let .scheduledWindow(endsAt):
                    if let endsAt {
                        return "Ventana hasta las \(SettingsLockFormatting.timeOfDay(endsAt)) (\(SettingsLockFormatting.countdown(endsAt.timeIntervalSince(now))))"
                    }
                    return "Ventana semanal de 24 horas activa."
                case let .cooldownWindow(until):
                    return "Desbloqueo temporal · quedan \(SettingsLockFormatting.countdown(until.timeIntervalSince(now)))"
                }
            }()
            lockBannerCard(
                icon: "lock.open.fill",
                tint: ThresholdTheme.accentSage,
                title: "Edición habilitada",
                pillText: "Abierto",
                subtitle: subtitle,
                subtitleTint: ThresholdTheme.inkSecondary,
                monospacedSubtitle: true
            )
        }
    }

    private func lockBannerCard(
        icon: String,
        tint: Color,
        title: String,
        pillText: String,
        subtitle: String,
        subtitleTint: Color,
        monospacedSubtitle: Bool
    ) -> some View {
        let cardContent = ThresholdCardSurface {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(tint)
                        .accessibilityHidden(true)

                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(ThresholdTheme.inkPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Spacer(minLength: 8)

                    ThresholdPill(pillText, tint: tint)
                }

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(subtitle)
                        .font(
                            monospacedSubtitle
                                ? Font.system(size: 12.5, weight: .medium).monospacedDigit()
                                : Font.system(size: 12.5)
                        )
                        .foregroundStyle(subtitleTint)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 8)

                    if onOpenSettings != nil {
                        HStack(spacing: 3) {
                            Text("Ajustes")
                                .font(.system(size: 12.5, weight: .semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10.5, weight: .semibold))
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(ThresholdTheme.accentSage)
                    }
                }
            }
        }

        return Group {
            if let onOpenSettings {
                Button(action: onOpenSettings) {
                    cardContent
                        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Abre la pestaña Ajustes")
            } else {
                cardContent
                    .accessibilityElement(children: .combine)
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
        if norm.cooldownMinutes > 0 {
            parts.append("enfriamiento \(ThresholdFormatting.shortDurationMinutes(norm.cooldownMinutes))")
        }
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
