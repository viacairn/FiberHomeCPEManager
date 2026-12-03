import SwiftUI
import FHCPECore

struct DDNSDraft {
    var wanID = ""
    var providerChoice = "dyndns"
    var customProvider = ""
    var hostname = ""
    var username = ""
    var password = ""
    var enabled = false

    init(entry: DDNSEntry? = nil, wans: [WANConnectionRef] = []) {
        wanID = entry?.wan.id ?? wans.first?.id ?? ""
        if let entry {
            let known = DDNSInput.providers.contains(entry.provider)
            providerChoice = known ? entry.provider : "Others"
            customProvider = known ? "" : entry.provider
            hostname = entry.hostname; username = entry.username; password = entry.password
            enabled = entry.enabled
        }
    }

    func input(wans: [WANConnectionRef]) -> DDNSInput? {
        guard let wan = wans.first(where: { $0.id == wanID }) else { return nil }
        return DDNSInput(wan: wan, provider: providerChoice == "Others" ? customProvider : providerChoice,
                         hostname: hostname, username: username, password: password, enabled: enabled)
    }

    var validationError: String? {
        let provider = (providerChoice == "Others" ? customProvider : providerChoice)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let host = hostname.trimmingCharacters(in: .whitespacesAndNewlines)
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let pass = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard [provider, host, user, pass].allSatisfy({ !$0.isEmpty && $0.count <= 64 }) else {
            return L10n.t("服务商地址、域名、用户名和密码均须为 1–64 个字符。",
                          "Provider, hostname, username, and password must each be 1–64 characters.")
        }
        return nil
    }
}

struct PortMappingDraft {
    var wanID = ""
    var localIP = ""
    var internalPort = ""
    var internalEnd = ""
    var externalPort = ""
    var externalEnd = ""
    var proto: PortMappingProtocol = .tcp
    var enabled = false

    init(wans: [WANConnectionRef] = []) { wanID = wans.first?.id ?? "" }

    init(entry: PortMappingEntry, wans: [WANConnectionRef]) {
        wanID = entry.wan.id; localIP = entry.localIP
        internalPort = String(entry.internalPort); internalEnd = String(entry.internalEnd)
        externalPort = String(entry.externalPort); externalEnd = String(entry.externalEnd)
        proto = entry.proto; enabled = entry.enabled
    }

    mutating func setExternalPort(_ value: String) {
        let previous = externalPort
        if externalEnd.isEmpty || externalEnd == previous { externalEnd = value }
        if internalPort.isEmpty || internalPort == previous { internalPort = value }
        if internalEnd.isEmpty || internalEnd == previous { internalEnd = value }
        externalPort = value
    }

    func input(wans: [WANConnectionRef]) -> PortMappingInput? {
        guard let wan = wans.first(where: { $0.id == wanID }),
              let firstInternal = Int(internalPort.trimmingCharacters(in: .whitespacesAndNewlines)),
              let lastInternal = Int(internalEnd.trimmingCharacters(in: .whitespacesAndNewlines)),
              let firstExternal = Int(externalPort.trimmingCharacters(in: .whitespacesAndNewlines)),
              let lastExternal = Int(externalEnd.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return nil
        }
        return PortMappingInput(wan: wan,
                                localIP: localIP.trimmingCharacters(in: .whitespacesAndNewlines),
                                internalPort: firstInternal, internalEnd: lastInternal,
                                externalPort: firstExternal, externalEnd: lastExternal,
                                proto: proto, enabled: enabled)
    }
}

@MainActor extension ShellModel {
    var availableDDNSWANs: [WANConnectionRef] {
        wanConnections.filter { wan in ddnsEntries.filter { $0.wan.id == wan.id }.count < 4 }
    }

    var availablePortMappingWANs: [WANConnectionRef] {
        wanConnections.filter { wan in
            portMappings.filter { $0.wan.id == wan.id }.count < PortMappingService.maxEntriesPerWAN
        }
    }

    func presentDDNSEditor(_ entry: DDNSEntry?) {
        guard data.isLive, !advancedBusy, !advancedSaving else { return }
        editingDDNS = entry
        let candidateWANs = entry == nil ? (availableDDNSWANs.isEmpty ? wanConnections : availableDDNSWANs) : wanConnections
        ddnsDraft = DDNSDraft(entry: entry, wans: candidateWANs)
        ddnsEditorPresented = true
    }

    func dismissDDNSEditor() {
        ddnsEditorPresented = false; editingDDNS = nil; ddnsDraft = DDNSDraft()
    }

    func presentPortMappingEditor(_ entry: PortMappingEntry?) {
        guard data.isLive, !advancedBusy, !advancedSaving else { return }
        editingPortMapping = entry
        let candidateWANs = entry == nil
            ? (availablePortMappingWANs.isEmpty ? wanConnections : availablePortMappingWANs)
            : wanConnections
        portMappingDraft = entry.map { PortMappingDraft(entry: $0, wans: candidateWANs) }
            ?? PortMappingDraft(wans: candidateWANs)
        portMappingEditorPresented = true
    }

    func dismissPortMappingEditor() {
        portMappingEditorPresented = false; editingPortMapping = nil; portMappingDraft = PortMappingDraft()
    }

    /// The shell owns writes and editor lifetime, including while a poll is stale.
    func performAdvancedMutation(_ action: @escaping @MainActor () async throws -> Void,
                                 onSuccess: @escaping @MainActor () -> Void = {}) {
        guard data.isLive, !advancedBusy, !advancedSaving else { return }
        advancedSaving = true
        advancedTask = Task { [weak self] in
            guard let self else { return }
            defer { if !Task.isCancelled { self.advancedSaving = false; self.advancedTask = nil } }
            do {
                try await action()
                guard !Task.isCancelled else { return }
                onSuccess()
            } catch {
                guard !Task.isCancelled, !(error is CancellationError),
                      error as? CPEError != .authentication else { return }
                self.notices.show(error.localizedDescription, tone: .error)
            }
        }
    }
}
