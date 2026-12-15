import CallKit
import AVFoundation

/// Reports calls to CallKit and relays the user's actions in the native call UI.
final class CallKitController: NSObject, CXProviderDelegate {
    var onAnswer: (@MainActor (UUID) -> Void)?
    var onEnd: (@MainActor (UUID) -> Void)?
    var onAudioSession: (@MainActor (Bool) -> Void)?

    private let provider: CXProvider
    private let controller = CXCallController()

    override init() {
        let configuration = CXProviderConfiguration()
        configuration.supportsVideo = false
        configuration.maximumCallGroups = 1
        configuration.maximumCallsPerCallGroup = 1
        configuration.supportedHandleTypes = [.generic]
        provider = CXProvider(configuration: configuration)
        super.init()
        provider.setDelegate(self, queue: .main)
    }

    /// Shows an incoming call from `caller`; `completion` receives CallKit's error, if any.
    func reportIncoming(_ id: UUID, from caller: String, completion: @escaping (Error?) -> Void) {
        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .generic, value: caller)
        update.localizedCallerName = caller
        update.hasVideo = false
        Log.callKit.notice("Reporting incoming call", attributes: ["call.id": .string(id.uuidString)])
        provider.reportNewIncomingCall(with: id, update: update) { error in
            if let error {
                Log.callKit.error(
                    "Incoming call report failed",
                    attributes: ["call.id": .string(id.uuidString), "error": .string(Self.describe(error))])
            } else {
                Log.callKit.notice("Incoming call reported", attributes: ["call.id": .string(id.uuidString)])
            }
            completion(error)
        }
    }

    func reportEnded(_ id: UUID, reason: CXCallEndedReason) {
        Log.callKit.notice(
            "Call ended", attributes: ["call.id": .string(id.uuidString), "reason": .int(reason.rawValue)])
        provider.reportCall(with: id, endedAt: nil, reason: reason)
    }

    /// Describes `error` by domain and code, naming the code if it is an incoming-call error.
    static func describe(_ error: Error) -> String {
        let nsError = error as NSError
        var text = "\(nsError.domain) \(nsError.code)"
        if nsError.domain == CXErrorDomainIncomingCall,
            let code = CXErrorCodeIncomingCallError.Code(rawValue: nsError.code)
        {
            text += " (\(name(of: code)))"
        }
        return "\(text): \(nsError.localizedDescription)"
    }

    private static func name(of code: CXErrorCodeIncomingCallError.Code) -> String {
        switch code {
        case .unknown: "unknown"
        case .unentitled: "unentitled"
        case .callUUIDAlreadyExists: "callUUIDAlreadyExists"
        case .filteredByDoNotDisturb: "filteredByDoNotDisturb"
        case .filteredByBlockList: "filteredByBlockList"
        case .filteredDuringRestrictedSharingMode: "filteredDuringRestrictedSharingMode"
        case .callIsProtected: "callIsProtected"
        case .filteredBySensitiveParticipants: "filteredBySensitiveParticipants"
        @unknown default: "unrecognised"
        }
    }

    /// Answers `id` as though the user had in the call UI.
    func requestAnswer(_ id: UUID) {
        controller.request(CXTransaction(action: CXAnswerCallAction(call: id))) { _ in }
    }

    /// Ends `id` as though the user had in the call UI.
    func requestEnd(_ id: UUID) {
        controller.request(CXTransaction(action: CXEndCallAction(call: id))) { _ in }
    }

    func providerDidReset(_ provider: CXProvider) {
        Log.callKit.notice("Provider reset")
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        Log.callKit.notice("Answer action", attributes: ["call.id": .string(action.callUUID.uuidString)])
        MainActor.assumeIsolated { onAnswer?(action.callUUID) }
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        Log.callKit.notice("End action", attributes: ["call.id": .string(action.callUUID.uuidString)])
        MainActor.assumeIsolated { onEnd?(action.callUUID) }
        action.fulfill()
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        Log.callKit.notice("Audio session activated")
        MainActor.assumeIsolated { onAudioSession?(true) }
    }

    func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
        Log.callKit.notice("Audio session deactivated")
        MainActor.assumeIsolated { onAudioSession?(false) }
    }
}
