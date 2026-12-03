import Testing
import Foundation
@testable import FHCPECore

// MARK: - Signal Bars, CellRecord ID, Band Labeling

struct CoreModelFixTests {
    @Test func metricFormatterBarsCoversAllContiguousRanges() {
        // Below -125 -> 0
        #expect(MetricFormatter.bars(rsrp: -140, sinr: nil, isNR: true) == 0)
        #expect(MetricFormatter.bars(rsrp: -125.1, sinr: nil, isNR: false) == 0)
        // [-125, -115) -> NR gets 1 bar, LTE gets 0 bars
        #expect(MetricFormatter.bars(rsrp: -125, sinr: nil, isNR: true) == 1)
        #expect(MetricFormatter.bars(rsrp: -125, sinr: nil, isNR: false) == 0)
        #expect(MetricFormatter.bars(rsrp: -120, sinr: nil, isNR: true) == 1)
        #expect(MetricFormatter.bars(rsrp: -120, sinr: nil, isNR: false) == 0)
        // [-115, -105) -> 1
        #expect(MetricFormatter.bars(rsrp: -115, sinr: nil, isNR: false) == 1)
        #expect(MetricFormatter.bars(rsrp: -105.1, sinr: nil, isNR: true) == 1)
        // [-105, -95) -> 2
        #expect(MetricFormatter.bars(rsrp: -105, sinr: nil, isNR: true) == 2)
        #expect(MetricFormatter.bars(rsrp: -95.1, sinr: nil, isNR: false) == 2)
        // [-95, -85) -> 3
        #expect(MetricFormatter.bars(rsrp: -95, sinr: nil, isNR: true) == 3)
        #expect(MetricFormatter.bars(rsrp: -85.1, sinr: nil, isNR: false) == 3)
        // [-85, -1] -> 4
        #expect(MetricFormatter.bars(rsrp: -85, sinr: nil, isNR: true) == 4)
        #expect(MetricFormatter.bars(rsrp: -1, sinr: nil, isNR: false) == 4)
        // Out of range / invalid -> nil
        #expect(MetricFormatter.bars(rsrp: 0, sinr: nil, isNR: true) == nil)
        #expect(MetricFormatter.bars(rsrp: 10, sinr: nil, isNR: false) == nil)
        #expect(MetricFormatter.bars(rsrp: .nan, sinr: nil, isNR: true) == nil)
        #expect(MetricFormatter.bars(rsrp: -.infinity, sinr: nil, isNR: true) == nil)
        // SINR fallback when RSRP is nil
        #expect(MetricFormatter.bars(rsrp: nil, sinr: -2, isNR: true) == 0)
        #expect(MetricFormatter.bars(rsrp: nil, sinr: 15, isNR: true) == 3)
        #expect(MetricFormatter.bars(rsrp: nil, sinr: nil, isNR: true) == nil)
    }

    @Test func cellRecordIDIncludesChannelToDistinguishCoSitedCarriers() {
        let carrierA = CellRecord(tech: .nr, band: "n78", pci: "101", channel: "634464", state: .serving)
        let carrierB = CellRecord(tech: .nr, band: "n78", pci: "101", channel: "627264", state: .neighbor)
        let noChannel = CellRecord(tech: .nr, band: "n78", pci: "101", channel: nil, state: .neighbor)
        #expect(carrierA.id == "nr-n78-101-634464")
        #expect(carrierB.id == "nr-n78-101-627264")
        #expect(noChannel.id == "nr-n78-101-")
        #expect(Set([carrierA.id, carrierB.id, noChannel.id]).count == 3)
    }

    @Test func bandLabelRespectsRATForLowNumberedNRBands() {
        for band in ["1", "3", "5", "8", "28", "41", "78"] {
            #expect(LG6851Adapter.bandLabel(band, isNR: true) == "n\(band)")
        }
        for band in ["1", "3", "5", "8", "28", "41"] {
            #expect(LG6851Adapter.bandLabel(band, isNR: false) == "B\(band)")
        }
        #expect(LG6851Adapter.bandLabel("0", isNR: true) == nil)
        #expect(LG6851Adapter.bandLabel("N41", isNR: true) == "N41")
        #expect(LG6851Adapter.bandLabel("B3", isNR: false) == "B3")
        // Serving NR cell fallback in parseCells uses isNR: true for bands <= 71.
        let cells = LG6851ExtendedAdapter.parseCells(
            servingBand: "41",
            servingPci: "205",
            servingRsrp: "-88",
            servingSinr: "12",
            servingArfcn: "504990",
            lteBand: "28",
            pcis: nil, bands: nil, rsrps: nil, sinrs: nil, arfcns: nil
        )
        #expect(cells.first?.band == "n41")
        #expect(cells.last?.band == "B28")
    }
}

// MARK: - Adapter Error Propagation & Capabilities

private final class ScriptedRPC: DeviceRPC, @unchecked Sendable {
    private let lock = NSLock()
    private var handlers: [(String, JSONValue) throws -> JSONValue]
    private var recorded: [(method: String, data: JSONValue)] = []

    init(_ handlers: [(String, JSONValue) throws -> JSONValue]) {
        self.handlers = handlers
    }

    var calls: [(method: String, data: JSONValue)] { lock.withLock { recorded } }

    func call(_ method: String, data: JSONValue, publicAccess: Bool) async throws -> JSONValue {
        let handler: (String, JSONValue) throws -> JSONValue = lock.withLock {
            recorded.append((method, data))
            return handlers.removeFirst()
        }
        return try handler(method, data)
    }
}

struct AdapterErrorHandlingTests {
    private func baseSnapshotReply(cellLockEnable: String = "0", smsCount: String = "0", nrBand: String = "41") -> JSONValue {
        .object([
            "model": .string("LG6851F"),
            "firmware": .string("RP0112"),
            "smsCount": .string(smsCount),
            "cellLockEnable": .string(cellLockEnable),
            "bandLockEnable": .string("0"),
            "radio.NR_Band": .string(nrBand),
            "radio.BAND": .string(""),
            "wanStatus": .string("Connected"),
            "ethernetStatus": .string("Unconfigured")
        ])
    }

    @Test func snapshotSetsSMSCapabilityEvenWhenInboxIsEmptyAndLabelsLowNRBand() async throws {
        let rpc = ScriptedRPC([
            { _, _ in self.baseSnapshotReply(smsCount: "0", nrBand: "41") },
            { _, _ in .object([:]) }
        ])
        let snapshot = try await LG6851Adapter(rpc: rpc).snapshot()
        #expect(snapshot.capabilities.sms == true)
        #expect(snapshot.nr.band == "n41")
        #expect(snapshot.activeTech == .nr)
    }

    @Test func snapshotPropagatesAuthenticationAndCancellationFromCarrierRead() async {
        let authRPC = ScriptedRPC([
            { _, _ in self.baseSnapshotReply() },
            { _, _ in throw CPEError.authentication }
        ])
        await #expect(throws: CPEError.authentication) {
            _ = try await LG6851Adapter(rpc: authRPC).snapshot()
        }

        let cancelRPC = ScriptedRPC([
            { _, _ in self.baseSnapshotReply() },
            { _, _ in throw CancellationError() }
        ])
        await #expect(throws: CancellationError.self) {
            _ = try await LG6851Adapter(rpc: cancelRPC).snapshot()
        }
    }

    @Test func snapshotIgnoresNonAuthCarrierReadFailure() async throws {
        let rpc = ScriptedRPC([
            { _, _ in self.baseSnapshotReply() },
            { _, _ in throw CPEError.malformedResponse }
        ])
        let snapshot = try await LG6851Adapter(rpc: rpc).snapshot()
        #expect(snapshot.carriers.isEmpty)
        #expect(snapshot.model == "LG6851F")
    }

    @Test func snapshotPropagatesLockedCellReadFailureWhenCellLockIsOn() async {
        let rpc = ScriptedRPC([
            { _, _ in self.baseSnapshotReply(cellLockEnable: "1") },
            { _, _ in throw CPEError.malformedResponse }
        ])
        await #expect(throws: CPEError.malformedResponse) {
            _ = try await LG6851Adapter(rpc: rpc).snapshot()
        }
    }
}

// MARK: - Extended Adapter SMS Fixes

struct ExtendedSMSFixTests {
    @Test func undatedMessagesSortBeforeDatedAndNeverPinThreadToTop() async throws {
        let payload: JSONValue = .object([
            "session_item_1": .object([
                "session_phone": .string("10010"),
                "message_item_1": .object([
                    "childnode": .string("1"), "rcvorsend": .string("recv"),
                    "isOpened": .string("0"), "time": .string(""),
                    "msg_content": .string("undated message")
                ]),
                "message_item_2": .object([
                    "childnode": .string("2"), "rcvorsend": .string("recv"),
                    "isOpened": .string("1"), "time": .string("2026/10/09 10:00:00"),
                    "msg_content": .string("dated message")
                ])
            ]),
            "session_item_2": .object([
                "session_phone": .string("10086"),
                "message_item_1": .object([
                    "childnode": .string("3"), "rcvorsend": .string("recv"),
                    "isOpened": .string("0"), "time": .string(""),
                    "msg_content": .string("only undated")
                ])
            ])
        ])
        let rpc = ScriptedRPC([{ _, _ in payload }])
        let threads = try await LG6851ExtendedAdapter(rpc: rpc).threads()
        #expect(threads.map(\.phone) == ["10010", "10086"])
        let first = try #require(threads.first)
        #expect(first.messages.map(\.body) == ["undated message", "dated message"])
        #expect(first.lastMessage?.body == "dated message")
    }

    @Test func missingOrNonNumericChildnodeSetsChildnodeNilAndMarkReadSkipsNonNumeric() async throws {
        let payload: JSONValue = .object([
            "session_item_1": .object([
                "session_phone": .string("10010"),
                "message_item_21": .object([
                    "rcvorsend": .string("recv"), "isOpened": .string("0"),
                    "time": .string("2026/10/09 10:00:00"), "msg_content": .string("missing childnode")
                ]),
                "message_item_22": .object([
                    "childnode": .string("abc"), "rcvorsend": .string("recv"),
                    "isOpened": .string("0"), "time": .string("2026/10/09 10:01:00"),
                    "msg_content": .string("non-numeric childnode")
                ]),
                "message_item_23": .object([
                    "childnode": .string("7"), "rcvorsend": .string("recv"),
                    "isOpened": .string("0"), "time": .string("2026/10/09 10:02:00"),
                    "msg_content": .string("valid childnode")
                ])
            ])
        ])
        let rpc = ScriptedRPC([{ _, _ in payload }])
        let messages = try #require(try await LG6851ExtendedAdapter(rpc: rpc).threads().first?.messages)
        #expect(messages[0].id == "message_item_21")
        #expect(messages[0].childnode == nil)
        #expect(messages[1].id == "message_item_22")
        #expect(messages[1].childnode == nil)
        #expect(messages[2].id == "7")
        #expect(messages[2].childnode == "7")

        let markRPC = RecordingRPC()
        try await LG6851ExtendedAdapter(rpc: markRPC).markRead(childnodes: ["message_item_21", "abc", "", "7"])
        #expect(markRPC.calls.count == 1)
        #expect(markRPC.calls.first?.data["url"].text == "InternetGatewayDevice.X_FH_MobileNetwork.SMS_Recv.SMS_RecvMsg.7.isOpened")
    }

    @Test func sendSMSUsesUCS2ForAnyNonASCIIAndRejectsExplicitFailures() async throws {
        let rpc = RecordingRPC()
        _ = try await LG6851ExtendedAdapter(rpc: rpc).sendSMS(to: "10010", body: "Hello 123!")
        _ = try await LG6851ExtendedAdapter(rpc: rpc).sendSMS(to: "10010", body: "café")
        _ = try await LG6851ExtendedAdapter(rpc: rpc).sendSMS(to: "10010", body: "10€")
        #expect(rpc.calls.map { $0.data["encode_schema"].text } == ["GSM_8BIT", "GSM_UCS2", "GSM_UCS2"])

        let falseStrRPC = RecordingRPC()
        falseStrRPC.reply = .object(["success": .string("false")])
        await #expect(throws: CPEError.rejected) {
            try await LG6851ExtendedAdapter(rpc: falseStrRPC).sendSMS(to: "10010", body: "hi")
        }

        let falseBoolRPC = RecordingRPC()
        falseBoolRPC.reply = .object(["success": .bool(false)])
        await #expect(throws: CPEError.rejected) {
            try await LG6851ExtendedAdapter(rpc: falseBoolRPC).sendSMS(to: "10010", body: "hi")
        }

        let errStatusRPC = RecordingRPC()
        errStatusRPC.reply = .object(["ERRORSTATUS": .string("400")])
        await #expect(throws: CPEError.rejected) {
            try await LG6851ExtendedAdapter(rpc: errStatusRPC).sendSMS(to: "10010", body: "hi")
        }

        let authStatusRPC = RecordingRPC()
        authStatusRPC.reply = .object(["ERRORSTATUS": .string("401")])
        await #expect(throws: CPEError.authentication) {
            try await LG6851ExtendedAdapter(rpc: authStatusRPC).sendSMS(to: "10010", body: "hi")
        }
    }
}

// MARK: - PortMapping & DDNS Rollback + Trimming

struct ServiceRollbackTests {
    private let wan = WANConnectionRef(device: 1, link: .ipoe, name: "1_INTERNET_R_VID_", enabled: true)

    @Test func portMappingAddRollsBackOrphanedRowOnWriteFailure() async {
        let input = PortMappingInput(wan: wan, localIP: "192.168.8.120",
                                     internalPort: 8080, internalEnd: 8080,
                                     externalPort: 18080, externalEnd: 18080,
                                     proto: .tcp, enabled: true)
        let rpc = ScriptedRPC([
            { _, _ in .object(["data": .array([])]) },
            { _, _ in .object(["portMap": .string("5")]) },
            { _, _ in .object(["success": .string("false")]) },
            { _, _ in .object(["success": .string("true")]) }
        ])
        await #expect(throws: CPEError.rejected) {
            _ = try await PortMappingService(rpc: rpc).add(input)
        }
        #expect(rpc.calls.map(\.method) == ["get_xml_childnode_value", "add_xmlnode", "set_value_by_xmlnode", "del_xmlnode"])
        #expect(rpc.calls.last?.data["index"] == .number(5))
    }

    @Test func portMappingAddSkipsRollbackOnAuthenticationFailure() async {
        let input = PortMappingInput(wan: wan, localIP: "192.168.8.120",
                                     internalPort: 8080, internalEnd: 8080,
                                     externalPort: 18080, externalEnd: 18080,
                                     proto: .tcp, enabled: true)
        let rpc = ScriptedRPC([
            { _, _ in .object(["data": .array([])]) },
            { _, _ in .object(["portMap": .string("5")]) },
            { _, _ in throw CPEError.authentication }
        ])
        await #expect(throws: CPEError.authentication) {
            _ = try await PortMappingService(rpc: rpc).add(input)
        }
        #expect(rpc.calls.map(\.method) == ["get_xml_childnode_value", "add_xmlnode", "set_value_by_xmlnode"])
    }

    @Test func ddnsAddRollsBackOrphanedRowOnWriteFailureAndTrimsProvider() async {
        let input = DDNSInput(wan: wan, provider: "  dyndns \n", hostname: "host.example.invalid",
                              username: "user", password: "secret", enabled: true)
        #expect(input.provider == "dyndns")

        let rpc = ScriptedRPC([
            { _, _ in .object(["data": .array([])]) },
            { _, _ in .object(["ddns": .string("2")]) },
            { _, _ in .object(["success": .string("false")]) },
            { _, _ in .object(["success": .string("true")]) }
        ])
        await #expect(throws: CPEError.rejected) {
            _ = try await DDNSService(rpc: rpc).add(input)
        }
        #expect(rpc.calls.map(\.method) == ["get_xml_childnode_value", "add_xmlnode", "set_value_by_xmlnode", "del_xmlnode"])
        #expect(rpc.calls.last?.data["index"] == .number(2))
    }

    @Test func ddnsAddSkipsRollbackOnAuthenticationFailure() async {
        let input = DDNSInput(wan: wan, provider: "dyndns", hostname: "host.example.invalid",
                              username: "user", password: "secret", enabled: true)
        let rpc = ScriptedRPC([
            { _, _ in .object(["data": .array([])]) },
            { _, _ in .object(["ddns": .string("2")]) },
            { _, _ in throw CPEError.authentication }
        ])
        await #expect(throws: CPEError.authentication) {
            _ = try await DDNSService(rpc: rpc).add(input)
        }
        #expect(rpc.calls.map(\.method) == ["get_xml_childnode_value", "add_xmlnode", "set_value_by_xmlnode"])
    }
}

// MARK: - LocalTransport Trimming & DeviceSession Baseline Reset

@Suite(.serialized)
struct TransportAndSessionFixTests {
    @Test func localTransportDecryptsEncryptedReplyWithTrailingWhitespace() async throws {
        let server = try FakeCPE()
        server.enableTrailingWhitespaceOnEncryptedReply()
        let port = try server.start()
        defer { server.stop() }
        let transport = LocalTransport(address: try DeviceAddress("http://127.0.0.1:\(port)"))
        let model = try await LG6851Adapter(rpc: transport).identify()
        #expect(model == "LG6851F")
        await transport.close()
    }

    @Test func deviceSessionConnectResetsTrafficBaseline() async throws {
        let server = try FakeCPE()
        server.configureCounterOnlyTraffic(rxBytes: "1000000")
        let port = try server.start()
        defer { server.stop() }

        let session = DeviceSession(address: try DeviceAddress("http://127.0.0.1:\(port)"))
        let first = try await session.connect(username: "admin", password: "test-password")
        #expect(first.snapshot.downloadBps == nil)

        server.configureCounterOnlyTraffic(rxBytes: "2000000")
        let second = try await session.refresh()
        #expect(second.snapshot.downloadBps != nil)

        // Reconnect must reset the baseline so the first sample does not compute a cross-session delta.
        server.configureCounterOnlyTraffic(rxBytes: "3000000")
        let reconnected = try await session.connect(username: "admin", password: "test-password")
        #expect(reconnected.snapshot.downloadBps == nil)
        await session.close()
    }
}

// MARK: - FirmwareNodes Tests

@Suite(.serialized)
struct FirmwareNodesTests {
    @Test func reportSkippedRowsPostsLocalizedNotificationOnlyWhenCountPositive() {
        final class Box: @unchecked Sendable { var messages: [String] = [] }
        let box = Box()
        let token = NotificationCenter.default.addObserver(
            forName: .firmwareRowsSkipped, object: nil, queue: nil
        ) { note in
            if let message = note.userInfo?["message"] as? String {
                box.messages.append(message)
            }
        }
        defer { NotificationCenter.default.removeObserver(token) }

        FirmwareNodes.reportSkippedRows(0, table: "DDNS")
        #expect(box.messages.isEmpty)

        L10n.withLanguage(.zhHans) {
            FirmwareNodes.reportSkippedRows(2, table: "DDNS 表")
        }
        L10n.withLanguage(.en) {
            FirmwareNodes.reportSkippedRows(3, table: "DDNS table")
        }
        #expect(box.messages.count == 2)
        #expect(box.messages[0].contains("2 条记录"))
        #expect(box.messages[1].contains("3 row(s) in DDNS table"))
    }

    @Test func checkWriteReplyValidatesSuccessRejectionAuthAndUncertain() throws {
        try FirmwareNodes.checkWriteReply(.object(["success": .bool(true)]))
        try FirmwareNodes.checkWriteReply(.object(["success": .string("true")]))
        try FirmwareNodes.checkWriteReply(.object(["success": .string("1")]))
        try FirmwareNodes.checkWriteReply(.object(["result": .string("0")]))

        #expect(throws: CPEError.rejected) {
            try FirmwareNodes.checkWriteReply(.object(["success": .bool(false)]))
        }
        #expect(throws: CPEError.rejected) {
            try FirmwareNodes.checkWriteReply(.object(["success": .string("false")]))
        }
        #expect(throws: CPEError.rejected) {
            try FirmwareNodes.checkWriteReply(.object(["result": .string("1")]))
        }
        #expect(throws: CPEError.rejected) {
            try FirmwareNodes.checkWriteReply(.object(["ERRORSTATUS": .string("400")]))
        }
        for code in ["401", "403", "418"] {
            #expect(throws: CPEError.authentication) {
                try FirmwareNodes.checkWriteReply(.object(["ERRORSTATUS": .string(code)]))
            }
        }
        #expect(throws: CPEError.uncertain) {
            try FirmwareNodes.checkWriteReply(.object([:]))
        }
        #expect(throws: CPEError.malformedResponse) {
            try FirmwareNodes.checkWriteReply(.array([]))
        }
    }
}

// MARK: - SharedSnapshotStore, WidgetSnapshot, Preferences Tests

struct SharedSnapshotAndPreferencesTests {
    @Test func sharedSnapshotStoreRoundTripsSnapshotAndLanguageAndClears() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fhcpem-store-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = SharedSnapshotStore(directory: dir)
        #expect(store.isAvailable)
        #expect(store.read() == nil)
        #expect(store.readLanguage() == nil)

        var raw = DeviceSnapshot()
        raw.model = "LG6851F"
        raw.network = "5G"
        raw.uplink = .cellular
        raw.uplinkAvailable = true
        raw.signalBars = 4
        raw.downloadBps = 25_000_000
        raw.updated = Date(timeIntervalSince1970: 1_700_000_000)

        let snap = WidgetSnapshot(snapshot: raw, stale: false, latency: "12 ms", language: .en)
        #expect(snap.isLive)
        #expect(snap.effectiveState == .connected)
        #expect(snap.language == .en)

        store.write(snap)
        let loaded = try #require(store.read())
        #expect(loaded == snap)

        store.writeLanguage(.zhHans)
        #expect(store.readLanguage() == .zhHans)

        store.clear()
        #expect(store.read() == nil)
        #expect(store.readLanguage() == .zhHans)
    }

    @Test func widgetSnapshotFactoryStatesAndStaleFlag() {
        var raw = DeviceSnapshot()
        raw.model = "LG6851F"
        let stale = WidgetSnapshot(snapshot: raw, stale: true, language: .zhHans)
        #expect(!stale.isLive)
        #expect(stale.effectiveState == .stale)
        #expect(WidgetSnapshot.unconfigured.state == .unconfigured)
        #expect(WidgetSnapshot.disconnected.state == .disconnected)
    }

    @Test func preferencesPersistsMenuBarStyleRememberAndLanguageInIsolatedSuite() {
        let suiteName = "prefs-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

        let prefs = Preferences(defaults: defaults)
        #expect(prefs.menuBarStyle == .signalOnly)
        #expect(prefs.rememberConnection == false)
        #expect(prefs.language == .system)

        prefs.menuBarStyle = .signalAndRate
        prefs.rememberConnection = true
        prefs.language = .en

        let reloaded = Preferences(defaults: defaults)
        #expect(reloaded.menuBarStyle == .signalAndRate)
        #expect(reloaded.rememberConnection == true)
        #expect(reloaded.language == .en)
        #expect(Preferences.loadStoredLanguage(defaults: defaults) == .en)
    }
}

// MARK: - Bilingual Localization Tests

struct LocalizationTests {
    @Test func systemLanguageResolutionFollowsPreferredLanguages() {
        #expect(AppLanguage.resolveSystem(preferredLanguages: ["zh-Hans-CN", "en-US"]) == .zhHans)
        #expect(AppLanguage.resolveSystem(preferredLanguages: ["zh-Hant-TW"]) == .zhHans)
        #expect(AppLanguage.resolveSystem(preferredLanguages: ["ZH-CN"]) == .zhHans)
        #expect(AppLanguage.resolveSystem(preferredLanguages: ["en-US", "zh-Hans-US"]) == .en)
        #expect(AppLanguage.resolveSystem(preferredLanguages: ["ja-JP"]) == .en)
        #expect(AppLanguage.resolveSystem(preferredLanguages: []) == .en)
    }

    @Test func l10nTranslatesAndFormatsInBothLanguages() {
        L10n.withLanguage(.zhHans) {
            #expect(L10n.isChinese)
            #expect(L10n.t("中文", "English") == "中文")
            #expect(L10n.t("中文", "English", language: .en) == "English")
            #expect(L10n.format("共 %d 台设备", "%d devices", 4) == "共 4 台设备")
            #expect(AppLanguage.system.title == "跟随系统")
        }
        L10n.withLanguage(.en) {
            #expect(!L10n.isChinese)
            #expect(L10n.t("中文", "English") == "English")
            #expect(L10n.t("中文", "English", language: .zhHans) == "中文")
            #expect(L10n.format("共 %d 台设备", "%d devices", 4) == "4 devices")
            #expect(AppLanguage.system.title == "System")
        }
        #expect(AppLanguage.system.displayTitle == "跟随系统 / System")
        #expect(AppLanguage.zhHans.displayTitle == "简体中文")
        #expect(AppLanguage.en.displayTitle == "English")
    }

    @Test func coreUserFacingStringsProduceBothChineseAndEnglish() {
        let wan = WANConnectionRef(device: 2, link: .ipoe, name: "WAN2", enabled: true)
        var snapshot = DeviceSnapshot()
        snapshot.wanConnected = true
        snapshot.ethernetConnected = false

        let pairs: [(zh: String, en: String)] = [
            (
                L10n.withLanguage(.zhHans) { CPEError.authentication.localizedDescription },
                L10n.withLanguage(.en) { CPEError.authentication.localizedDescription }
            ),
            (
                L10n.withLanguage(.zhHans) { UplinkTarget.cellular.title },
                L10n.withLanguage(.en) { UplinkTarget.cellular.title }
            ),
            (
                L10n.withLanguage(.zhHans) { AntennaType.automatic.title },
                L10n.withLanguage(.en) { AntennaType.automatic.title }
            ),
            (
                L10n.withLanguage(.zhHans) { MetricFormatter.formatDuration(90_000) ?? "" },
                L10n.withLanguage(.en) { MetricFormatter.formatDuration(90_000) ?? "" }
            ),
            (
                L10n.withLanguage(.zhHans) { snapshot.formattedUplinkEvidence },
                L10n.withLanguage(.en) { snapshot.formattedUplinkEvidence }
            ),
            (
                L10n.withLanguage(.zhHans) { DHCPReservationError.invalidIPAddress.localizedDescription },
                L10n.withLanguage(.en) { DHCPReservationError.invalidIPAddress.localizedDescription }
            ),
            (
                L10n.withLanguage(.zhHans) { DDNSInput(wan: wan, provider: "", hostname: "", username: "", password: "", enabled: false).validationError ?? "" },
                L10n.withLanguage(.en) { DDNSInput(wan: wan, provider: "", hostname: "", username: "", password: "", enabled: false).validationError ?? "" }
            ),
            (
                L10n.withLanguage(.zhHans) { PortMappingInput(wan: wan, localIP: "bad", internalPort: 80, internalEnd: 80, externalPort: 80, externalEnd: 80, proto: .tcp, enabled: true).validationError ?? "" },
                L10n.withLanguage(.en) { PortMappingInput(wan: wan, localIP: "bad", internalPort: 80, internalEnd: 80, externalPort: 80, externalEnd: 80, proto: .tcp, enabled: true).validationError ?? "" }
            ),
            (
                L10n.withLanguage(.zhHans) { PasswordInputIssue.empty.message },
                L10n.withLanguage(.en) { PasswordInputIssue.empty.message }
            ),
            (
                L10n.withLanguage(.zhHans) { DeviceGlyph.router.title },
                L10n.withLanguage(.en) { DeviceGlyph.router.title }
            ),
            (
                L10n.withLanguage(.zhHans) { wan.title },
                L10n.withLanguage(.en) { wan.title }
            ),
            (
                L10n.withLanguage(.zhHans) { MenuBarStyle.signalOnly.title },
                L10n.withLanguage(.en) { MenuBarStyle.signalOnly.title }
            )
        ]

        for pair in pairs {
            #expect(!pair.zh.isEmpty)
            #expect(!pair.en.isEmpty)
            #expect(pair.zh != pair.en)
        }
    }
}
