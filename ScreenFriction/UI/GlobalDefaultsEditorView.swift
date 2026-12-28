import SwiftUI

public struct GlobalDefaultsEditorView: View {
    private let appearance: AppAppearance
    private let onSave: (GlobalRuleDefaults) -> Bool

    @Environment(\.dismiss) private var dismiss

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
    private let autoRegisterUnknownApps: Bool
    @State private var showLockedRejectionAlert: Bool = false

    public init(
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
        _cooldownMinutes = State(initialValue: norm.cooldownMinutes)
        _hasDailyLimit = State(initialValue: norm.dailyEntryLimit != nil)
        _dailyEntryLimit = State(initialValue: norm.dailyEntryLimit ?? 3)
        _isEmergencyOnCap = State(initialValue: isEmergency)
        _emergencyHoldSeconds = State(initialValue: emergencySec)
        _overtimeAlertEnabled = State(initialValue: norm.overtimeAlertEnabled)
        _overtimeAlertMinutes = State(initialValue: norm.overtimeAlertMinutes)
        self.autoRegisterUnknownApps = norm.autoRegisterUnknownApps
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
                            cooldownMinutes: cooldownMinutes,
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
