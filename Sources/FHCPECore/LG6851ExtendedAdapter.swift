import Foundation

/// Read/write adapters for features whose firmware contract is only partially verified.
///
/// Each method is implemented against node names that the device itself publishes in
/// `get_xmlnode_js_file`, but the *response shape* for these containers has not been
/// confirmed on a live unit. They are therefore reachable only through an adapter that
/// reports the corresponding capability as disabled, and the UI shows them as 适配中.
/// No method here is called on a timer, and no write is retried after a timeout.
public struct LG6851ExtendedAdapter: Sendable {
    public let rpc: any DeviceRPC
    public init(rpc: any DeviceRPC) { self.rpc = rpc }

    // MARK: SMS

    private static let recvRoot = "InternetGatewayDevice.X_FH_MobileNetwork.SMS_Recv."

    /// SMS conversations, grouped by the remote number.
    ///
    /// The firmware exposes a dedicated `get_sms_data` method (the web UI's
    /// `$multipost("get_value_by_xmlnode|get_sms_data")`). Its reply is::
    ///
    ///     session_item_1: { session_phone: "10010",
    ///                       message_item_21: { childnode, msg_content, time,
    ///                                          rcvorsend, isOpened, key_index }, ... }
    ///
    /// Earlier versions guessed per-field xmlnode names (`From`, `Content`,
    /// `ReceivedTime`), which this firmware never returns — that is why the inbox looked
    /// empty while the device reported 26 messages.
    public func threads() async throws -> [SMSThread] {
        let reply = try await rpc.call("get_sms_data", data: .null, publicAccess: false)
        guard case .object(let sessions) = reply else { return [] }

        var grouped: [String: [(order: Int, message: SMSMessage)]] = [:]
        let sortedSessionKeys = sessions.keys.sorted { Self.trailingIndex($0) < Self.trailingIndex($1) }

        for sessionKey in sortedSessionKeys {
            guard let value = sessions[sessionKey], case .object(let body) = value else { continue }
            let rawPhone = (body["session_phone"]?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let phone = rawPhone.isEmpty ? L10n.t("未知号码", "Unknown Number") : rawPhone
            let messageKeys = body.keys
                .filter { $0.hasPrefix("message_item") }
                .sorted { Self.trailingIndex($0) < Self.trailingIndex($1) }

            for key in messageKeys {
                guard let item = body[key], case .object(let fields) = item else { continue }
                guard let content = fields["msg_content"]?.text,
                      !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                let rawDir = fields["rcvorsend"]?.text?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased() ?? ""
                let isSent = (rawDir == "send" || rawDir == "1")
                let rawChild = fields["childnode"]?.text?.trimmingCharacters(in: .whitespacesAndNewlines)
                let validChild: String? = rawChild.flatMap { value in
                    guard !value.isEmpty, value.utf8.allSatisfy({ (48...57).contains($0) }),
                          Int(value) != nil else { return nil }
                    return value
                }
                let idToken = validChild ?? key
                // Sent and received messages live in separate firmware tables (`SMS_SendMsg` vs
                // `SMS_RecvMsg`) whose `childnode` indices both start at 1. Prefixing sent IDs
                // prevents SwiftUI `ForEach` identity collisions in mixed conversations while
                // keeping `childnode` intact (or nil if non-numeric) for `markRead`.
                let uniqueID = isSent ? "send-\(idToken)" : idToken
                let normalizedDate = Self.normalizeDate(fields["time"]?.text)
                let order = Int(fields["key_index"]?.text ?? "") ?? Self.trailingIndex(key)
                let message = SMSMessage(
                    id: uniqueID,
                    sender: phone,
                    body: content,
                    date: normalizedDate,
                    isRead: isSent ? true : (fields["isOpened"]?.text == "1"),
                    isSent: isSent,
                    childnode: validChild
                )
                grouped[phone, default: []].append((order: order, message: message))
            }
        }

        var out: [SMSThread] = []
        for (phone, indexedMessages) in grouped where !indexedMessages.isEmpty {
            let sorted = indexedMessages.sorted { lhs, rhs in
                let leftKey = SMSThreadMerge.sortableDateKey(lhs.message.date)
                let rightKey = SMSThreadMerge.sortableDateKey(rhs.message.date)
                if leftKey != rightKey {
                    return leftKey < rightKey
                }
                return lhs.order < rhs.order
            }.map(\.message)
            out.append(SMSThread(phone: phone, messages: sorted))
        }
        // Most recent conversation first, with phone number as deterministic tie-breaker.
        // Undated placeholder ("—") sorts earlier than any real timestamp.
        out.sort { lhs, rhs in
            let leftDate = SMSThreadMerge.sortableDateKey(lhs.lastMessage?.date ?? "")
            let rightDate = SMSThreadMerge.sortableDateKey(rhs.lastMessage?.date ?? "")
            if leftDate != rightDate { return leftDate > rightDate }
            return lhs.phone < rhs.phone
        }
        return out
    }

    private static func trailingIndex(_ key: String) -> Int {
        guard let lastPart = key.split(separator: "_").last, let value = Int(lastPart) else { return 0 }
        return value
    }

    private static func normalizeDate(_ raw: String?) -> String {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return "—"
        }
        return raw.replacingOccurrences(of: "-", with: "/")
    }

    /// Marks received messages as read using `set_single_by_xmlnode` per numeric message node.
    public func markRead(childnodes: [String]) async throws {
        let nodes = childnodes
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } && Int($0) != nil }
        guard !nodes.isEmpty else { return }
        for node in nodes {
            try await FirmwareNodes(rpc: rpc).setSingle(Self.recvRoot + "SMS_RecvMsg.\(node).isOpened", "1")
        }
    }

    /// Sends one SMS through `send_msg`, the method the device's own SMS page uses.
    ///
    /// Encoding follows the firmware's rule: any non-ASCII character forces UCS-2.
    /// Never retried automatically; the caller keeps the draft on failure.
    @discardableResult
    public func sendSMS(to number: String, body: String) async throws -> Bool {
        let trimmedNumber = number.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedNumber.isEmpty, !trimmedBody.isEmpty else { throw CPEError.rejected }
        let needsUCS2 = trimmedBody.unicodeScalars.contains { $0.value > 127 }
        let reply = try await rpc.call("send_msg", data: .object([
            "recv_number": .string(trimmedNumber),
            "encode_schema": .string(needsUCS2 ? "GSM_UCS2" : "GSM_8BIT"),
            "content": .string(trimmedBody)
        ]), publicAccess: false)
        if let errStatus = reply["ERRORSTATUS"].text, !errStatus.isEmpty, errStatus != "0" {
            if ["401", "403", "418"].contains(errStatus) { throw CPEError.authentication }
            throw CPEError.rejected
        }
        if reply["success"] == .bool(false) || reply["success"].text?.lowercased() == "false" || reply["success"].text == "0" {
            throw CPEError.rejected
        }
        let result = reply["result"].text ?? ""
        // The device answers `result: 0` on success, and the web UI also treats an empty
        // result (without failure indicators) as success.
        guard result == "0" || result.isEmpty else { throw CPEError.rejected }
        return true
    }

    // MARK: Cell scan

    /// Discoverable cells, built from the firmware's parallel neighbour arrays.
    ///
    /// Live capture (RP0112) returned `PCI_NBR=101,423,676`, `BAND_NBR=N78,N78,N78`,
    /// `RSRP_NBR=-83,-89,-97`, `SINR_NBR=7,1,-8`, `EARFCN_NBR=634464,634464,634464`.
    /// The cells are index-aligned; the one whose PCI matches `NR_PCI` is the serving cell.
    /// No scan action exists in the verified API, so this reads the current neighbour set
    /// rather than triggering a fresh sweep.
    public func discoverableCells() async throws -> [CellRecord] {
        let r = try await FirmwareNodes(rpc: rpc).read([
            "servingBand": "X_FH_MobileNetwork.RadioSignalParameter.NR_Band",
            "servingPci": "X_FH_MobileNetwork.RadioSignalParameter.NR_PCI",
            "servingRsrp": "X_FH_MobileNetwork.RadioSignalParameter.SSB_RSRP",
            "servingSinr": "X_FH_MobileNetwork.RadioSignalParameter.SSB_SINR",
            "servingArfcn": "X_FH_MobileNetwork.RadioSignalParameter.EARFCN_NBR",
            "lteBand": "X_FH_MobileNetwork.RadioSignalParameter.BAND",
            "ltePci": "X_FH_MobileNetwork.RadioSignalParameter.PCI",
            "lteRsrp": "X_FH_MobileNetwork.RadioSignalParameter.RSRP",
            "lteSinr": "X_FH_MobileNetwork.RadioSignalParameter.SINR",
            "pcis": "X_FH_MobileNetwork.RadioSignalParameter.PCI_NBR",
            "bands": "X_FH_MobileNetwork.RadioSignalParameter.BAND_NBR",
            "rsrps": "X_FH_MobileNetwork.RadioSignalParameter.RSRP_NBR",
            "sinrs": "X_FH_MobileNetwork.RadioSignalParameter.SINR_NBR",
            "arfcn": "X_FH_MobileNetwork.RadioSignalParameter.EARFCN_NBR"
        ])

        return Self.parseCells(
            servingBand: r["servingBand"].text,
            servingPci: r["servingPci"].text,
            servingRsrp: r["servingRsrp"].text,
            servingSinr: r["servingSinr"].text,
            servingArfcn: r["servingArfcn"].text,
            lteBand: r["lteBand"].text,
            pcis: r["pcis"].text,
            bands: r["bands"].text,
            rsrps: r["rsrps"].text,
            sinrs: r["sinrs"].text,
            arfcns: r["arfcn"].text,
            ltePci: r["ltePci"].text,
            lteRsrp: r["lteRsrp"].text,
            lteSinr: r["lteSinr"].text
        )
    }

    public static func parseCells(
        servingBand: String?,
        servingPci: String?,
        servingRsrp: String?,
        servingSinr: String?,
        servingArfcn: String?,
        lteBand: String?,
        pcis: String?,
        bands: String?,
        rsrps: String?,
        sinrs: String?,
        arfcns: String?,
        ltePci: String? = nil,
        lteRsrp: String? = nil,
        lteSinr: String? = nil
    ) -> [CellRecord] {
        let nrBandLabel = LG6851Adapter.bandLabel(servingBand, isNR: true)
        let lteBandLabel = LG6851Adapter.bandLabel(lteBand, isNR: false)
        let primaryNRPci = (nrBandLabel != nil || lteBandLabel == nil) ? LG6851Adapter.single(servingPci) : nil
        let primaryLTEPci = (nrBandLabel == nil && lteBandLabel != nil) ? LG6851Adapter.single(ltePci) : nil
        let pciList = Self.list(pcis)
        let bandList = Self.list(bands)
        let rsrpList = Self.list(rsrps)
        let sinrList = Self.list(sinrs)
        let arfcnList = Self.list(arfcns)
        var cells: [CellRecord] = []
        var matchedNRServing = false
        var matchedLTEServing = false
        for (index, pci) in pciList.enumerated() {
            guard !pci.isEmpty else { continue }
            let rawBand = bandList.nonEmpty(at: index)
            let tech = Self.tech(band: rawBand, fallback: (nrBandLabel == nil && lteBandLabel != nil) ? .lte : .nr)
            let isServing: Bool
            if tech == .nr, !matchedNRServing, let primaryNRPci, pci == primaryNRPci {
                matchedNRServing = true
                isServing = true
            } else if tech == .lte, !matchedLTEServing, let primaryLTEPci, pci == primaryLTEPci {
                matchedLTEServing = true
                isServing = true
            } else {
                isServing = false
            }
            cells.append(CellRecord(
                tech: tech,
                band: Self.normalizedBand(rawBand, tech: tech),
                pci: pci,
                channel: arfcnList.nonEmpty(at: index),
                rsrp: rsrpList.nonEmpty(at: index),
                sinr: sinrList.nonEmpty(at: index),
                state: isServing ? .serving : .neighbor
            ))
        }
        // If the neighbour arrays omit the serving cell, add it from the dedicated fields.
        if !matchedNRServing, let pci = primaryNRPci {
            cells.insert(CellRecord(
                tech: .nr,
                band: nrBandLabel ?? "—",
                pci: pci,
                channel: LG6851Adapter.single(servingArfcn),
                rsrp: LG6851Adapter.single(servingRsrp),
                sinr: LG6851Adapter.single(servingSinr),
                state: .serving), at: 0)
        }
        // LTE is only listed when the firmware reports an LTE band at all; the live unit
        // leaves it empty and still echoes a stale PCI, which must not become a row.
        if let lteBandLabel, !cells.contains(where: { $0.tech == .lte }) {
            if let pci = primaryLTEPci {
                cells.insert(CellRecord(
                    tech: .lte,
                    band: lteBandLabel,
                    pci: pci,
                    channel: LG6851Adapter.single(servingArfcn),
                    rsrp: LG6851Adapter.single(lteRsrp),
                    sinr: LG6851Adapter.single(lteSinr),
                    state: .serving), at: 0)
            } else {
                cells.append(CellRecord(tech: .lte, band: lteBandLabel, pci: "—", state: .unconnected))
            }
        }
        return cells
    }

    private static func list(_ raw: String?) -> [String] {
        guard let raw, !raw.isEmpty else { return [] }
        return raw.split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func tech(band: String?, fallback: RadioTech = .nr) -> RadioTech {
        guard let band = band?.uppercased(), band.count > 1, band.dropFirst().allSatisfy(\.isNumber) else {
            return fallback
        }
        if band.hasPrefix("N") { return .nr }
        if band.hasPrefix("B") { return .lte }
        return fallback
    }

    private static func normalizedBand(_ band: String?, tech: RadioTech) -> String {
        LG6851Adapter.bandLabel(band, isNR: tech == .nr) ?? "—"
    }
}

extension Array where Element == String {
    /// Index-aligned parallel arrays from the firmware may contain empty slots or be shorter
    /// than the PCI list; empty/missing elements must read as "unknown" without shifting indices.
    func nonEmpty(at index: Int) -> String? {
        guard indices.contains(index) else { return nil }
        let value = self[index]
        return value.isEmpty ? nil : value
    }
}

extension Array {
    /// Index-aligned parallel arrays from the firmware may be shorter than the PCI list;
    /// a missing element must read as "unknown", never crash.
    func value(at index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
