import SwiftUI

public struct AppRuleEditorView: View {
    private let existingRule: AppRule?
    private let existingPassKeys: Set<String>
    private let groups: [AppGroup]
    private let isSettingsLocked: Bool
    private let appearance: AppAppearance
    private let onSave: (AppRule) -> Bool
    private let onDelete: ((UUID) -> Bool)?

    @Environment(\.dismiss) private var dismiss

    @State private var displayName: String
    @State private var isEnabled: Bool
    @State private var groupID: UUID?
    @State private var baseHoldSeconds: Int
    @State private var progressiveStepSeconds: Int
    @State private var maxHoldSeconds: Int
    @State private var passMinutes: Int
    @State private var cooldownMinutes: Int
    @State private var hasDailyLimit: Bool
    @State private var dailyEntryLimit: Int
    @State private var isEmergencyOnCap: Bool
    @State private var emergencyHoldSeconds: Int
    @State private var overtimeAlertEnabled: Bool
    @State private var overtimeAlertMinutes: Int
    @State private var launchURLString: String
    @State private var presetSelectedName: String?
    @State private var presetFilledURL: String?
    @State private var showLockedRejectionAlert: Bool = false

    public init(
        existingRule: AppRule?,
        defaults: GlobalRuleDefaults,
        existingPassKeys: Set<String>,
        groups: [AppGroup],
        isSettingsLocked: Bool = false,
        appearance: AppAppearance = .system,
        onSave: @escaping (AppRule) -> Bool,
        onDelete: ((UUID) -> Bool)? = nil
    ) {
        let normalizedExisting = existingRule?.normalized()
        self.existingRule = normalizedExisting
        self.existingPassKeys = existingPassKeys
        self.groups = groups
        self.isSettingsLocked = isSettingsLocked
        self.appearance = appearance
        self.onSave = onSave
        self.onDelete = onDelete

        let normDefaults = defaults.normalized()
        let sourceCap = normalizedExisting?.capBehavior ?? normDefaults.capBehavior
        let emergencySec: Int
        let emergencyMode: Bool
        switch sourceCap {
        case .hardBlock:
            emergencyMode = false
            emergencySec = CapBehavior.defaultEmergencySeconds
        case let .emergencyHold(seconds):
            emergencyMode = true
            emergencySec = seconds
        }

        _displayName = State(initialValue: normalizedExisting?.displayName ?? "")
        _isEnabled = State(initialValue: normalizedExisting?.isEnabled ?? true)
        _groupID = State(initialValue: normalizedExisting?.groupID)
        _baseHoldSeconds = State(initialValue: normalizedExisting?.baseHoldSeconds ?? normDefaults.baseHoldSeconds)
        _progressiveStepSeconds = State(initialValue: normalizedExisting?.progressiveStepSeconds ?? normDefaults.progressiveStepSeconds)
        _maxHoldSeconds = State(initialValue: normalizedExisting?.maxHoldSeconds ?? normDefaults.maxHoldSeconds)
        _passMinutes = State(initialValue: normalizedExisting?.passMinutes ?? normDefaults.passMinutes)
        _cooldownMinutes = State(initialValue: normalizedExisting?.cooldownMinutes ?? normDefaults.cooldownMinutes)
        _hasDailyLimit = State(initialValue: (normalizedExisting?.dailyEntryLimit ?? normDefaults.dailyEntryLimit) != nil)
        _dailyEntryLimit = State(initialValue: normalizedExisting?.dailyEntryLimit ?? normDefaults.dailyEntryLimit ?? 3)
        _isEmergencyOnCap = State(initialValue: emergencyMode)
        _emergencyHoldSeconds = State(initialValue: emergencySec)
        _overtimeAlertEnabled = State(initialValue: normalizedExisting?.overtimeAlertEnabled ?? normDefaults.overtimeAlertEnabled)
        _overtimeAlertMinutes = State(initialValue: normalizedExisting?.overtimeAlertMinutes ?? normDefaults.overtimeAlertMinutes)
        _launchURLString = State(initialValue: normalizedExisting?.launchURLString ?? "")
    }

    private var availablePresets: [AppLaunchCatalog.AppPreset] {
        AppLaunchCatalog.presets.filter { !existingPassKeys.contains($0.id) }
    }

    private var hasValidName: Bool {
        displayName.unicodeScalars.contains { CharacterSet.alphanumerics.contains($0) }
    }

    private var isDuplicateNewApp: Bool {
        guard existingRule == nil, hasValidName else { return false }
        return existingPassKeys.contains(AppNameSanitizer.passKey(for: displayName))
    }

    private var canSave: Bool {
        hasValidName && !isDuplicateNewApp
    }

    private var maxHoldStops: [Int] {
        let base = min(120, max(1, baseHoldSeconds))
        let firstMultiple = ((base / 5) + 1) * 5
        return [base] + Array(stride(from: firstMultiple, through: 600, by: 5))
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                ThresholdTheme.bgCanvas.ignoresSafeArea()

                Form {
                    if existingRule == nil, !availablePresets.isEmpty {
                        Section("Apps rápidas") {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(availablePresets) { preset in
                                        Button {
                                            presetSelectedName = preset.displayName
                                            presetFilledURL = preset.launchURLString ?? ""
                                            displayName = preset.displayName
                                            launchURLString = preset.launchURLString ?? ""
                                        } label: {
                                            Text(preset.displayName)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(
                                                    displayName == preset.displayName
                                                        ? ThresholdTheme.accentSageInk
                                                        : ThresholdTheme.inkPrimary
                                                )
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 7)
                                                .background(
                                                    Capsule()
                                                        .fill(
                                                            displayName == preset.displayName
                                                                ? ThresholdTheme.accentSage
                                                                : ThresholdTheme.bgCardElevated
                                                        )
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        .listRowBackground(ThresholdTheme.bgCard)
                    }

                    Section("Aplicación") {
                        TextField("Nombre (como figura en iOS)", text: $displayName)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()

                        if isDuplicateNewApp {
                            Text("Ya existe una regla para esta app. Editala desde la lista.")
                                .font(.system(size: 12.5))
                                .foregroundStyle(ThresholdTheme.accentTerracotta)
                        }

                        Toggle("Protección activa", isOn: $isEnabled)
                            .tint(ThresholdTheme.accentSage)
                            .disabled(existingRule == nil && isSettingsLocked)
                            .opacity(existingRule == nil && isSettingsLocked ? 0.55 : 1.0)

                        if existingRule == nil && isSettingsLocked {
                            Text("Con el bloqueo activo, las apps nuevas se crean con protección activa.")
                                .font(.system(size: 12))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                        }

                        if !groups.isEmpty {
                            Picker("Grupo compartido", selection: $groupID) {
                                Text("Sin grupo").tag(UUID?.none)
                                ForEach(groups) { group in
                                    Text(group.name).tag(Optional(group.id))
                                }
                            }
                        }
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    Section("Pausa y fricción progresiva") {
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
                        ThresholdStopSliderRow(
                            title: "Enfriamiento entre ingresos",
                            valueText: cooldownMinutes == 0
                                ? "Sin enfriamiento"
                                : ThresholdFormatting.durationMinutes(cooldownMinutes),
                            value: $cooldownMinutes,
                            stops: GlobalRuleDefaults.cooldownStops,
                            tint: cooldownMinutes > 0 ? ThresholdTheme.accentOchre : ThresholdTheme.accentSage
                        )
                        if cooldownMinutes > 0 {
                            Text("Al vencer el pase (o cerrar la app), queda bloqueada durante este tiempo.")
                                .font(.system(size: 12))
                                .foregroundStyle(ThresholdTheme.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    Section("Cupo diario de ingresos") {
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

                            Picker("Al agotar el cupo", selection: $isEmergencyOnCap) {
                                Text("Bloqueo total hasta mañana").tag(false)
                                Text("Pase de emergencia").tag(true)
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

                    Section("Aviso local de tiempo") {
                        Toggle("Avisarme al pasar el tiempo", isOn: $overtimeAlertEnabled)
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

                    Section {
                        TextField("https://... (opcional)", text: $launchURLString)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } header: {
                        Text("Enlace directo al entrar (opcional)")
                    } footer: {
                        Text("Para apps conocidas (como Binance o Lemon Cash) se resuelve automáticamente si queda vacío; si falla, usa tu Shortcut ScreenFrictionReturn.")
                            .foregroundStyle(ThresholdTheme.inkSecondary)
                    }
                    .listRowBackground(ThresholdTheme.bgCard)

                    if let existingRule, let onDelete {
                        Section {
                            Button(role: .destructive) {
                                if onDelete(existingRule.id) {
                                    dismiss()
                                } else {
                                    showLockedRejectionAlert = true
                                }
                            } label: {
                                Text("Eliminar regla")
                                    .frame(maxWidth: .infinity, alignment: .center)
                            }
                        }
                        .listRowBackground(ThresholdTheme.bgCard)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle(existingRule == nil ? "Nueva app" : existingRule!.displayName)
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
                        let saved = AppRule(
                            id: existingRule?.id ?? UUID(),
                            displayName: displayName,
                            isEnabled: isEnabled,
                            groupID: groupID,
                            baseHoldSeconds: baseHoldSeconds,
                            progressiveStepSeconds: progressiveStepSeconds,
                            maxHoldSeconds: max(baseHoldSeconds, maxHoldSeconds),
                            passMinutes: passMinutes,
                            cooldownMinutes: cooldownMinutes,
                            dailyEntryLimit: hasDailyLimit ? dailyEntryLimit : nil,
                            capBehavior: cap,
                            overtimeAlertEnabled: overtimeAlertEnabled,
                            overtimeAlertMinutes: overtimeAlertMinutes,
                            launchURLString: launchURLString
                        ).normalized()
                        if onSave(saved) {
                            dismiss()
                        } else {
                            showLockedRejectionAlert = true
                        }
                    }
                    .disabled(!canSave)
                    .foregroundStyle(canSave ? ThresholdTheme.accentSage : ThresholdTheme.inkMuted)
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
            .onChange(of: displayName) { _, newName in
                if let presetName = presetSelectedName,
                   newName != presetName,
                   let filledURL = presetFilledURL,
                   launchURLString == filledURL
                {
                    launchURLString = ""
                    presetSelectedName = nil
                    presetFilledURL = nil
                }
            }
        }
        .preferredColorScheme(appearance.colorScheme)
    }
}
