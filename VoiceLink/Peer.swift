import Foundation
import MultipeerConnectivity

enum VoiceTool: String, Codable, CaseIterable {
    case update = "update_selection"
    case confirm = "confirm_action"
    case finish = "update_and_confirm"
    case postpone = "defer"
    case back = "go_back"

    var needsValues: Bool { self == .update || self == .finish }
}

struct VoiceAction: Codable, Equatable {
    let tool: VoiceTool
    let revision: Int
    let values: [String]
}

struct VoicePrompt: Codable {
    let line: String
    let revision: Int
    let context: String
}

enum ActionResult: String, Codable {
    case updated, completed, deferred, invalid, stale, unavailable
}

/// One foreground demo call, one encrypted peer. No API key crosses this link.
enum Packet: Codable {
    case prompt(String, Int, String)
    case ready
    case pcm(Data)
    case action(String, VoiceAction)
    case result(String, ActionResult, VoicePrompt?)
    case muted(Bool)
    case failure(String)
    case hangUp
    case ping
    case pong
    case playback(String)
}

final class Peer: NSObject, MCSessionDelegate, MCNearbyServiceBrowserDelegate, MCNearbyServiceAdvertiserDelegate {
    static let service = "psst-voice"
    private let session: MCSession
    private let code: String
    private var browser: MCNearbyServiceBrowser?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var invited = false
    private var ended = false
    var connected: () -> Void = {}
    var receive: (Packet) -> Void = { _ in }
    var failed: (String) -> Void = { _ in }

    init(name: String, code: String) {
        session = MCSession(peer: MCPeerID(displayName: name), securityIdentity: nil, encryptionPreference: .required)
        self.code = code
        super.init()
        session.delegate = self
    }

    func advertise() {
        let host = MCNearbyServiceAdvertiser(peer: session.myPeerID,
            discoveryInfo: ["id": String(code.prefix(2))], serviceType: Self.service)
        advertiser = host
        host.delegate = self
        host.startAdvertisingPeer()
    }

    func find() {
        let search = MCNearbyServiceBrowser(peer: session.myPeerID, serviceType: Self.service)
        browser = search
        search.delegate = self
        search.startBrowsingForPeers()
    }

    // Give the ordered link a chance to deliver the reason before disconnecting.
    func finish(_ packet: Packet) {
        failed = { _ in }
        receive = { _ in }
        connected = {}
        send(packet)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.close() }
    }

    func send(_ packet: Packet) {
        guard !ended, let other = session.connectedPeers.first else { return }
        do {
            try session.send(JSONEncoder().encode(packet), toPeers: [other], with: .reliable)
        } catch { failed("Connection lost. Pair again.") }
    }

    func close() {
        guard !ended else { return }
        ended = true
        connected = {}
        receive = { _ in }
        failed = { _ in }
        browser?.stopBrowsingForPeers()
        advertiser?.stopAdvertisingPeer()
        session.disconnect()
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            guard !self.ended, !self.invited, context == Data(self.code.utf8) else {
                invitationHandler(false, nil)
                return
            }
            self.invited = true
            advertiser.stopAdvertisingPeer()
            invitationHandler(true, self.session)
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String:String]?) {
        DispatchQueue.main.async {
            guard !self.ended, !self.invited, info?["id"] == String(self.code.prefix(2)) else { return }
            self.invited = true
            browser.invitePeer(peerID, to: self.session, withContext: Data(self.code.utf8), timeout: 12)
        }
    }

    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            guard !self.ended else { return }
            if state == .connected {
                self.browser?.stopBrowsingForPeers()
                self.connected()
            } else if state == .notConnected {
                self.failed("Mac link ended. Check the code and reconnect.")
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard data.count < 512_000, let packet = try? JSONDecoder().decode(Packet.self, from: data) else { return }
        DispatchQueue.main.async { if !self.ended { self.receive(packet) } }
    }

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async { self.failed("Check Local Network access in Settings.") }
    }
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async { self.failed("Allow local network access, then retry.") }
    }
    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didReceive stream: InputStream, withName name: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName name: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName name: String, fromPeer peerID: MCPeerID, at url: URL?, withError error: Error?) {}
}
