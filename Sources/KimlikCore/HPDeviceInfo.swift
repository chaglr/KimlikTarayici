import Foundation

/// Read-only HP LEDM details. Missing endpoints and unsupported values are optional.
public struct HPPrinterStatus: Sendable, Equatable {
    public enum Category: Sendable, Equatable {
        case antiTheftEnabledSupplyDetected
        case bbcMediaDetected
        case calibrating
        case calibrationRequired
        case cancelJob
        case carriageJam
        case cartridgeFailure
        case dynamicSecurityCheckFailed
        case cartridgeInWrongOrder
        case cartridgeLow
        case cartridgeMissing
        case cartridgeVeryLow
        case closeDoorOrCover
        case consumableSubscriptionOptionNotSet
        case copying
        case copyJobError
        case displayMotorStalled
        case faxErrorMemoryOut
        case genuineHP
        case genuineHPSuppliesForAnotherPrinter
        case improperOrientationInTray
        case improperShutdown
        case incompatibleConsumable
        case initializing
        case inkSystemInitializing
        case inPowerSave
        case inputTrayFailedToOpen
        case insertOrCloseTray
        case jamInPrinter
        case maintenanceInProgress
        case mediaTooShortToAutoDuplex
        case mediaTooShortToPrint
        case mediaTooLongToAutoDuplex
        case nonHPSupplyDetected
        case orderCartridge
        case printerError
        case processing
        case ready
        case realTimeClockFailure
        case scannerAdfMispick
        case scannerAdfDoorOpen
        case scannerAdfJam
        case scanProcessing
        case scannerError
        case setupSupplyUpgradeFailed
        case sharedAddressError
        case shuttingDown
        case singleCartridgeMode
        case sizeMismatchInTray
        case sizeMismatchLargeMediaInTray
        case sizeMismatchSmallMediaInTray
        case subscribedPagesLow
        case subscribedPagesVeryLow
        case subscribedPagesOut
        case subscriptionConsumableNeedsEnrollment
        case subscriptionTemporaryUsageAllowed
        case subscriptionNeedToConnect
        case subscriptionImportantMessageAvailable
        case subscriptionSuccessful
        case subscriptionCancellationSuccessful
        case subscriptionNearingEnd
        case supplyUpgradeSuccess
        case supplyUpgradeFailed
        case thermalProtectionMode
        case trayAlmostEmpty
        case trayClosed
        case trayEmptyOrOpen
        case trayOpen
        case trialConsumableCountExceeded
        case upgradableSupply
        case usedConsumable
        case unknown(String)

        private static let known: [String: Category] = [
            "antiTheftEnabledSupplyDetected": .antiTheftEnabledSupplyDetected,
            "BBCMediaDetected": .bbcMediaDetected,
            "calibrating": .calibrating,
            "calibrationRequired": .calibrationRequired,
            "cancelJob": .cancelJob,
            "carriageJam": .carriageJam,
            "cartridgeFailure": .cartridgeFailure,
            "dynamicSecurityCheckFailed": .dynamicSecurityCheckFailed,
            "cartridgeInWrongOrder": .cartridgeInWrongOrder,
            "cartridgeLow": .cartridgeLow,
            "cartridgeMissing": .cartridgeMissing,
            "cartridgeVeryLow": .cartridgeVeryLow,
            "closeDoorOrCover": .closeDoorOrCover,
            "consumableSubscriptionOptionNotSet": .consumableSubscriptionOptionNotSet,
            "copying": .copying,
            "copyJobError": .copyJobError,
            "displayMotorStalled": .displayMotorStalled,
            "faxErrorMemoryOut": .faxErrorMemoryOut,
            "genuineHP": .genuineHP,
            "genuineHPSuppliesForAnotherPrinter": .genuineHPSuppliesForAnotherPrinter,
            "improperOrientationInTray": .improperOrientationInTray,
            "improperShutdown": .improperShutdown,
            "incompatibleConsumable": .incompatibleConsumable,
            "initializing": .initializing,
            "inkSystemInitializing": .inkSystemInitializing,
            "inPowerSave": .inPowerSave,
            "inputTrayFailedToOpen": .inputTrayFailedToOpen,
            "insertOrCloseTray": .insertOrCloseTray,
            "jamInPrinter": .jamInPrinter,
            "maintenanceInProgress": .maintenanceInProgress,
            "mediaTooShortToAutoDuplex": .mediaTooShortToAutoDuplex,
            "mediaTooShortToPrint": .mediaTooShortToPrint,
            "mediaTooLongToAutoDuplex": .mediaTooLongToAutoDuplex,
            "nonHPSupplyDetected": .nonHPSupplyDetected,
            "orderCartridge": .orderCartridge,
            "printerError": .printerError,
            "processing": .processing,
            "ready": .ready,
            "realTimeClockFailure": .realTimeClockFailure,
            "scannerAdfMispick": .scannerAdfMispick,
            "scannerAdfDoorOpen": .scannerAdfDoorOpen,
            "scannerAdfJam": .scannerAdfJam,
            "scanProcessing": .scanProcessing,
            "scannerError": .scannerError,
            "SETUPsupplyUpgradeFailed": .setupSupplyUpgradeFailed,
            "sharedAddressError": .sharedAddressError,
            "shuttingDown": .shuttingDown,
            "singleCartridgeMode": .singleCartridgeMode,
            "sizeMismatchInTray": .sizeMismatchInTray,
            "sizeMismatchLargeMediaInTray": .sizeMismatchLargeMediaInTray,
            "sizeMismatchSmallMediaInTray": .sizeMismatchSmallMediaInTray,
            "subscribedPagesLow": .subscribedPagesLow,
            "subscribedPagesVeryLow": .subscribedPagesVeryLow,
            "subscribedPagesOut": .subscribedPagesOut,
            "subscriptionConsumableNeedsEnrollment": .subscriptionConsumableNeedsEnrollment,
            "subscriptionConsumableTemporaryUsageAllowed": .subscriptionTemporaryUsageAllowed,
            "subscriptionNeedToConnect": .subscriptionNeedToConnect,
            "subscriptionImportantMessageAvailable": .subscriptionImportantMessageAvailable,
            "subscriptionSuccessful": .subscriptionSuccessful,
            "subscriptionCancellationSuccessful": .subscriptionCancellationSuccessful,
            "subscriptionNearingEnd": .subscriptionNearingEnd,
            "supplyUpgradeSuccess": .supplyUpgradeSuccess,
            "supplyUpgradeFailed": .supplyUpgradeFailed,
            "thermalProtectionMode": .thermalProtectionMode,
            "trayAlmostEmpty": .trayAlmostEmpty,
            "trayClosed": .trayClosed,
            "trayEmptyOrOpen": .trayEmptyOrOpen,
            "trayOpen": .trayOpen,
            "trialConsumableCountExceeded": .trialConsumableCountExceeded,
            "upgradableSupply": .upgradableSupply,
            "usedConsumable": .usedConsumable
        ]

        public init(rawValue: String) {
            self = Self.known[rawValue] ?? .unknown(rawValue)
        }
    }

    public struct InkLevel: Sendable, Equatable {
        public let label: String
        public let percent: Int
        public let state: String?
    }

    public struct PowerSettings: Sendable, Equatable {
        public let sleepAfterMinutes: Int?
        public let autoOffAfterMinutes: Int?
        public let autoOffEnabled: Bool?
    }

    /// The printer's own software. HP printers fetch updates from HP themselves; the app only shows the state.
    public struct Firmware: Sendable, Equatable {
        public let version: String
        public let date: Date?
        /// The printer installs updates on its own; nil when it does not say.
        public let installsUpdates: Bool?
        /// The printer found an update that is not installed yet.
        public let updateAvailable: Bool
    }

    public let categories: [Category]
    public let inkLevels: [InkLevel]
    public let power: PowerSettings?
    public let firmware: Firmware?
    public var isInPowerSave: Bool { categories.contains(.inPowerSave) }

    /// `powerXML` is ProductConfigDyn, which also names the firmware; `firmwareUpdateXML` is FirmwareUpdateDyn.
    public init(statusXML: String = "", consumablesXML: String = "", powerXML: String = "", firmwareUpdateXML: String = "") {
        categories = Self.parseCategories(statusXML)
        inkLevels = Self.parseInkLevels(consumablesXML)
        power = Self.parsePowerSettings(powerXML)
        firmware = Self.parseFirmware(config: powerXML, update: firmwareUpdateXML)
    }

    public var isEmpty: Bool { categories.isEmpty && inkLevels.isEmpty && power == nil && firmware == nil }

    /// Version and date from ProductInformation; the web update's settings and state from FirmwareUpdateDyn.
    public static func parseFirmware(config: String, update: String) -> Firmware? {
        guard let version = ESCLXMLNode.parse(config).firstDescendant("ProductInformation")?.firstDescendant("Version"),
              let revision = version.firstDescendant("Revision")?.value, !revision.isEmpty else { return nil }
        let date = version.firstDescendant("Date").flatMap {
            try? Date($0.value, strategy: Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())
        }
        let web = ESCLXMLNode.parse(update).descendants("FirmwareUpdate")
            .first { $0.firstDescendant("Class")?.value == "WebFWUpdate" }
        let installs: Bool? = switch web?.firstDescendant("AutomaticUpdate")?.value {
        case "enabled": true
        case "disabled": false
        default: nil
        }
        return Firmware(version: revision, date: date, installsUpdates: installs,
                        updateAvailable: web?.firstDescendant("Status")?.value == "available")
    }

    public static func parseCategories(_ xml: String) -> [Category] {
        ESCLXMLNode.parse(xml).descendants("StatusCategory").compactMap {
            $0.value.isEmpty ? nil : Category(rawValue: $0.value)
        }.reduce(into: []) { result, category in
            if !result.contains(category) { result.append(category) }
        }
    }

    public static func parseInkLevels(_ xml: String) -> [InkLevel] {
        ESCLXMLNode.parse(xml).descendants("ConsumableInfo").compactMap { node in
            guard let label = node.firstDescendant("ConsumableLabelCode")?.value, !label.isEmpty,
                  let value = node.firstDescendant("ConsumablePercentageLevelRemaining")?.value,
                  let percent = Int(value), (0...100).contains(percent) else { return nil }
            let state = node.firstDescendant("MeasuredQuantityState")?.value
            return InkLevel(label: label, percent: percent, state: state?.isEmpty == false ? state : nil)
        }
    }

    public static func parsePowerSettings(_ xml: String) -> PowerSettings? {
        let root = ESCLXMLNode.parse(xml)
        let sleep = root.firstDescendant("PowerSaveTimeout").flatMap { durationMinutes($0.value) }
        let autoOff = root.firstDescendant("AutoOffTime").flatMap { durationMinutes($0.value) }
        let enabled: Bool? = switch root.firstDescendant("AutoOffTimeSetting")?.value {
        case "enabled": true
        case "disabled": false
        default: nil
        }
        guard sleep != nil || autoOff != nil || enabled != nil else { return nil }
        return PowerSettings(sleepAfterMinutes: sleep, autoOffAfterMinutes: autoOff, autoOffEnabled: enabled)
    }

    /// LEDM uses integer values such as "5minutes" and "2hours"; "never" has no duration.
    public static func durationMinutes(_ raw: String) -> Int? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = value.prefix { $0.isASCII && $0.isNumber }
        guard let amount = Int(digits), amount > 0 else { return nil }
        let unit = value.dropFirst(digits.count)
        let multiplier: Int
        switch unit {
        case "minute", "minutes": multiplier = 1
        case "hour", "hours": multiplier = 60
        default: return nil
        }
        let (minutes, overflow) = amount.multipliedReportingOverflow(by: multiplier)
        return overflow ? nil : minutes
    }
}

/// GET-only client for the printer's port-80 management endpoints.
public struct HPDeviceInfoClient: Sendable {
    static let timeout: TimeInterval = 3
    static let maxXMLBytes = 1_000_000
    private let baseURL: URL
    private let session: URLSession
    private static let sharedSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        return URLSession(configuration: configuration)
    }()

    public init(baseURL: URL) {
        self.init(baseURL: baseURL, session: Self.sharedSession)
    }

    /// Test seam: a URLProtocol-backed session.
    init(baseURL: URL, session: URLSession) {
        self.baseURL = baseURL
        self.session = session
    }

    public func fetch() async -> HPPrinterStatus? {
        async let status = xml("DevMgmt/ProductStatusDyn.xml")
        async let ink = xml("DevMgmt/ConsumableConfigDyn.xml")
        async let power = xml("DevMgmt/ProductConfigDyn.xml")
        async let firmware = xml("FirmwareUpdate/FirmwareUpdateDyn.xml")
        let info = await HPPrinterStatus(statusXML: status, consumablesXML: ink, powerXML: power, firmwareUpdateXML: firmware)
        return Task.isCancelled || info.isEmpty ? nil : info
    }

    private func xml(_ path: String) async -> String {
        guard let root = ESCLClient.webPageURL(for: baseURL) else { return "" }
        var request = URLRequest(url: root.appending(path: path))
        request.httpMethod = "GET"
        request.timeoutInterval = Self.timeout
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  http.expectedContentLength <= Int64(Self.maxXMLBytes) else { return "" }
            var data = Data()
            for try await byte in bytes {
                guard data.count < Self.maxXMLBytes else { return "" }
                data.append(byte)
            }
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return ""
        }
    }
}
