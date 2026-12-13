import Foundation
import Network
import Testing
@testable import FHCPECore
@testable import FHCPEM

/// Minimal local TCP proxy that forwards to `FakeCPE` and can deterministically drop
/// the next N accepted connections to simulate offline / transient `URLError` windows.
private final class FaultProxy: @unchecked Sendable {
    private let listener: NWListener
    private let targetPort: NWEndpoint.Port
    private let queue = DispatchQueue(label: "fhcpem.test.faultproxy")
    private var dropsRemaining = 0
    private var totalDropped = 0

    init(targetPort: UInt16) throws {
        guard let port = NWEndpoint.Port(rawValue: targetPort) else {
            throw CPEError.unsupported("invalid target port")
        }
        self.targetPort = port
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        self.listener = try NWListener(using: params)
    }

    func start() throws -> UInt16 {
        let ready = DispatchSemaphore(value: 0)
        final class ErrorBox: @unchecked Sendable { var text: String? }
        let box = ErrorBox()
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready: ready.signal()
            case .failed(let error): box.text = "\(error)"; ready.signal()
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] client in
            self?.handle(client)
        }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 10) == .success else {
            throw CPEError.unsupported("fault proxy did not become ready")
        }
        if let text = box.text { throw CPEError.unsupported("fault proxy failed: \(text)") }
        guard let port = listener.port?.rawValue, port != 0 else {
            throw CPEError.unsupported("fault proxy has no port")
        }
        return port
    }

    func stop() { listener.cancel() }

    func dropNextConnections(_ count: Int) {
        queue.sync { dropsRemaining += count }
    }

    var droppedCount: Int {
        queue.sync { totalDropped }
    }

    private func handle(_ client: NWConnection) {
        if dropsRemaining > 0 {
            dropsRemaining -= 1
            totalDropped += 1
            client.start(queue: queue)
            client.cancel()
            return
        }
        let upstream = NWConnection(host: "127.0.0.1", port: targetPort, using: .tcp)
        client.start(queue: queue)
        upstream.start(queue: queue)
        Self.pipe(from: client, to: upstream) {
            client.cancel()
            upstream.cancel()
        }
        Self.pipe(from: upstream, to: client) {
            client.cancel()
            upstream.cancel()
        }
    }

    private static func pipe(from source: NWConnection, to destination: NWConnection,
                             onDone: @escaping @Sendable () -> Void) {
        source.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, isComplete, error in
            if let data, !data.isEmpty {
                destination.send(content: data, completion: .contentProcessed { sendError in
                    if sendError != nil || isComplete || error != nil {
                        onDone()
                    } else {
                        pipe(from: source, to: destination, onDone: onDone)
                    }
                })
            } else if isComplete || error != nil {
                onDone()
            } else {
                pipe(from: source, to: destination, onDone: onDone)
            }
        }
    }
}

@MainActor @Suite(.serialized)
struct AppStoreOrchestrationTests {
    private func connectedStore(
        _ body: @MainActor (AppStore, FakeCPE) async throws -> Void
    ) async throws {
        let server = try FakeCPE()
        let port = try server.start()
        defer { server.stop() }
        let suite = "fhcpem.orchestration.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppStore(
            preferences: Preferences(defaults: defaults),
            autoStartRefresh: false,
            reconnectInitialDelay: .milliseconds(20),
            reconnectRetryDelay: .milliseconds(30)
        )
        defer { store.shutdown() }
        store.model.draftAddress = "http://127.0.0.1:\(port)"
        store.model.draftPassword = "test-password"
        store.connect()
        try await waitUntil { store.model.data.isLive && !store.model.busy }
        try await body(store, server)
    }

    private func connectedProxiedStore(
        _ body: @MainActor (AppStore, FakeCPE, FaultProxy) async throws -> Void
    ) async throws {
        let server = try FakeCPE()
        let serverPort = try server.start()
        defer { server.stop() }
        let proxy = try FaultProxy(targetPort: serverPort)
        let proxyPort = try proxy.start()
        defer { proxy.stop() }
        let suite = "fhcpem.orchestration.proxy.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppStore(
            preferences: Preferences(defaults: defaults),
            autoStartRefresh: false,
            reconnectInitialDelay: .milliseconds(20),
            reconnectRetryDelay: .milliseconds(30)
        )
        defer { store.shutdown() }
        store.model.draftAddress = "http://127.0.0.1:\(proxyPort)"
        store.model.draftPassword = "test-password"
        store.connect()
        try await waitUntil {
            store.model.data.isLive && !store.model.busy
                && store.model.settings != nil
                && store.model.mobileNetwork != nil
                && store.model.radioLocks != nil && !store.model.lockBusy
                && store.model.smsLastSync != nil && !store.model.smsBusy
                && server.requestCount("get_xml_childnode_value") >= 4
        }
        try await body(store, server, proxy)
    }

    private func waitUntil(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while !condition(), clock.now < deadline {
            try await clock.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }

    @Test func pollingRenewsExpiredAuthenticationOnceAndPreservesDraft() async throws {
        try await connectedStore { store, server in
            try await waitUntil { store.model.settings != nil && store.model.mobileNetwork != nil }
            store.model.draftBody = "unsent draft"
            server.expireSession()
            await store.refreshOnce()
            try await waitUntil { !store.model.busy && server.requestCount("DO_WEB_LOGIN") == 2 }
            #expect(store.model.route == .main)
            #expect(store.model.data.isLive)
            #expect(store.model.draftBody == "unsent draft")
            #expect(server.requestCount("DO_WEB_LOGIN") == 2)
            #expect(store.model.connectError == nil)
        }
    }

    @Test func failedSilentRenewalReturnsToLoginAfterOneAttempt() async throws {
        try await connectedStore { store, server in
            try await waitUntil { store.model.settings != nil && store.model.mobileNetwork != nil }
            store.model.draftBody = "unsent draft"
            server.refuseSubsequentLogins()
            server.expireSession()
            await store.refreshOnce()
            try await waitUntil { store.model.route == .connect && !store.model.busy }
            #expect(server.requestCount("DO_WEB_LOGIN") == 2)
            #expect(store.model.connectError != nil)
            #expect(store.model.draftBody == "unsent draft")
            #expect(!store.model.data.isLive)
        }
    }

    @Test func settingsOperationRenewsExpiredAuthenticationQuietly() async throws {
        try await connectedStore { store, server in
            try await waitUntil {
                store.model.settings != nil && store.model.mobileNetwork != nil
                    && store.model.radioLocks != nil && !store.model.lockBusy
                    && store.model.smsLastSync != nil && !store.model.smsBusy
                    && server.requestCount("get_xml_childnode_value") >= 4
            }
            server.expireSession()
            store.model.saveLED(true)
            try await waitUntil { !store.model.busy && server.requestCount("DO_WEB_LOGIN") == 2 }
            #expect(server.requestCount("set_single_by_xmlnode") == 1)
            #expect(store.model.data.isLive)
            #expect(store.model.route == .main)
            #expect(!store.model.settingsBusy)
            #expect(!store.model.notices.notices.contains { $0.message == CPEError.authentication.errorDescription })
        }
    }

    @Test(arguments: [UplinkTarget.cellular, .ethernet, .aggregation])
    func acknowledgedUplinkRemainsSelectedWhenFirmwareReadbackLags(_ target: UplinkTarget) async throws {
        try await connectedStore { store, _ in
            try await waitUntil { store.model.settings != nil }
            store.switchUplink(target)
            try await waitUntil { !store.model.settingsBusy }
            #expect(store.model.settings?.activeUplink == target)
            #expect(store.model.uplinkSwitchTarget == nil)
        }
    }

    @Test func rebootIsSentOnceThenAutomaticallyReconnects() async throws {
        try await connectedStore { store, server in
            try await waitUntil { store.model.settings != nil && store.model.mobileNetwork != nil }
            store.model.tab = 2
            store.rebootDevice()
            #expect(store.model.rebooting)
            try await waitUntil { !store.model.data.isLive && server.requestCount("device_reboot") == 1 }
            #expect(store.model.settingsBusy)
            try await waitUntil(timeout: .seconds(5)) { !store.model.rebooting && store.model.data.isLive }
            #expect(server.requestCount("device_reboot") == 1)
            #expect(server.requestCount("DO_WEB_LOGIN") == 2)
            #expect(store.model.tab == 2)
            #expect(store.model.route == .main)
        }
    }

    @Test func rebootRecoveryOfflineThenOnlineReloadsSettingsAndMobileNetwork() async throws {
        try await connectedProxiedStore { store, server, proxy in
            store.model.settings = nil
            store.model.mobileNetwork = nil
            server.onRequest = { event in
                if event == "OK device_reboot" {
                    proxy.dropNextConnections(2)
                }
            }
            store.rebootDevice()
            #expect(store.model.rebooting)
            try await waitUntil { !store.model.data.isLive && server.requestCount("device_reboot") == 1 }
            try await waitUntil(timeout: .seconds(5)) {
                !store.model.rebooting && !store.model.settingsBusy && store.model.data.isLive
                    && store.model.settings != nil && store.model.mobileNetwork != nil
            }
            #expect(proxy.droppedCount == 2)
            #expect(server.requestCount("device_reboot") == 1)
            #expect(server.requestCount("DO_WEB_LOGIN") == 2)
            #expect(store.model.settings != nil)
            #expect(store.model.mobileNetwork != nil)
        }
    }

    @Test func switchUplinkRecoversFromTransientURLErrorAndReloadsSettings() async throws {
        try await connectedProxiedStore { store, server, proxy in
            store.model.settings = nil
            store.model.mobileNetwork = nil
            // Drop enough connections to defeat URLSession's transparent GET retry and
            // force a genuine URLError during `switchUplink` followed by `reconnect()`.
            proxy.dropNextConnections(3)
            store.switchUplink(.ethernet)
            try await waitUntil(timeout: .seconds(5)) {
                !store.model.settingsBusy && store.model.uplinkSwitchTarget == nil
                    && store.model.data.isLive
                    && store.model.settings != nil && store.model.mobileNetwork != nil
            }
            #expect(proxy.droppedCount == 3)
            #expect(server.requestCount("DO_WEB_LOGIN") == 2)
            #expect(store.model.settings != nil)
            #expect(store.model.mobileNetwork != nil)
        }
    }

    @Test func repeatedInvalidAddressesResetAndUpdateConnectError() async throws {
        let suite = "fhcpem.connecterror.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppStore(preferences: Preferences(defaults: defaults), autoStartRefresh: false)
        defer { store.shutdown() }

        L10n.withLanguage(.en) {
            store.model.draftPassword = "test-password"
            store.model.draftAddress = "not a valid host ::::"
            store.connect()
            let firstError = store.model.connectError
            #expect(firstError != nil)

            store.model.draftPassword = ""
            store.connect()
            #expect(store.model.connectError == "Please enter the password.")
            #expect(store.model.connectError != firstError)

            store.model.draftPassword = "test-password"
            store.model.draftAddress = "ftp://192.168.8.1"
            store.connect()
            #expect(store.model.connectError != nil)
            #expect(store.model.connectError != "Please enter the password.")
            #expect(store.model.connectError == CPEError.invalidAddress.errorDescription)

            store.model.draftAddress = "192.168.8.1/bad?x=1"
            store.connect()
            #expect(store.model.connectError == CPEError.invalidAddress.errorDescription)
        }
    }

    @Test func languagePreferenceUpdatesStoreState() async throws {
        try await connectedStore { store, _ in
            store.setLanguage(.en)
            #expect(store.language == .en)
            store.setLanguage(.zhHans)
            #expect(store.language == .zhHans)
        }
    }

    @Test func reloginReturnsToConnectWithoutAutoReconnectingAndClearsPassword() async throws {
        try await connectedStore { store, _ in
            store.relogin()
            #expect(store.model.route == .connect)
            #expect(store.model.busy == false)
            #expect(store.model.draftPassword == "")
            #expect(!store.model.draftAddress.isEmpty)
            #expect(store.model.draftUsername == "admin")
            try await Task.sleep(for: .milliseconds(80))
            #expect(store.model.route == .connect)
        }
    }

    @Test func forgetCredentialSyncsModelFlagAndPreservesActiveSessionAddress() async throws {
        try await connectedStore { store, _ in
            let initialLan = store.model.lanAddress
            #expect(!initialLan.isEmpty)

            store.forgetCredential()
            #expect(store.model.isRememberingCredential == false)
            #expect(store.model.savePassword == false)

            await store.refreshOnce()
            #expect(store.model.data.isLive == true)
            #expect(store.model.lanAddress == initialLan)
        }
    }
}
