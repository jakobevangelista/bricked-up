import CoreNFC
import Foundation

/// Errors that can happen while scanning a physical NFC tag.
enum NFCScanError: LocalizedError {
    case notSupported
    case alreadyScanning
    case cancelled
    case multipleTags
    case unsupportedTag
    case systemError(String)

    var errorDescription: String? {
        switch self {
        case .notSupported:
            return "NFC tag scanning is not available on this device."
        case .alreadyScanning:
            return "An NFC scan is already in progress."
        case .cancelled:
            return nil // User intentionally closed the NFC sheet; don't show an error banner.
        case .multipleTags:
            return "More than one NFC tag was detected. Hold just one tag near the top of your iPhone."
        case .unsupportedTag:
            return "This NFC tag type isn't supported. Try a standard NTAG213/215/216 tag."
        case .systemError(let message):
            return message
        }
    }
}

/// Scans physical NFC tags and returns their unique burned-in factory ID (hardware UID).
/// Because every NFC chip has a unique hardware serial number, you don't even have to
/// pre-write anything onto your tags—and random tags can't impersonate your paired key!
final class NFCManager: NSObject, NFCTagReaderSessionDelegate {
    private var session: NFCTagReaderSession?
    private var continuation: CheckedContinuation<String, Error>?
    private var didComplete = false

    /// Starts the iOS NFC scanning sheet and returns the scanned tag's hardware UID string.
    func scanTag(prompt: String) async throws -> String {
        guard NFCTagReaderSession.readingAvailable else {
            throw NFCScanError.notSupported
        }
        guard continuation == nil else {
            throw NFCScanError.alreadyScanning
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.main.async {
                self.didComplete = false
                self.continuation = continuation

                // Poll ISO 14443 (covers NTAG213/215/216, MIFARE) and ISO 15693 (covers ICODE tags).
                // Running delegate callbacks on .main keeps everything strictly ordered with zero races.
                let newSession = NFCTagReaderSession(
                    pollingOption: [.iso14443, .iso15693],
                    delegate: self,
                    queue: .main
                )
                newSession?.alertMessage = prompt
                self.session = newSession
                newSession?.begin()
            }
        }
    }

    // MARK: - NFCTagReaderSessionDelegate

    func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {
        // Ready to read when the tag touches the top edge of the iPhone.
    }

    func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        // Ignore the normal invalidation callback fired right after a successful tag read.
        guard !didComplete else { return }

        let nfcError = error as? NFCReaderError
        if nfcError?.code == .readerSessionInvalidationErrorUserCanceled {
            finish(with: .failure(NFCScanError.cancelled))
        } else if nfcError?.code == .readerSessionInvalidationErrorFirstNDEFTagRead {
            return
        } else {
            finish(with: .failure(NFCScanError.systemError(error.localizedDescription)))
        }
    }

    func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard tags.count == 1, let firstTag = tags.first else {
            finish(with: .failure(NFCScanError.multipleTags))
            session.invalidate(errorMessage: "Hold just one NFC tag near the top of your iPhone.")
            return
        }

        session.connect(to: firstTag) { [weak self] error in
            DispatchQueue.main.async {
                guard let self else { return }

                if let error {
                    self.finish(with: .failure(NFCScanError.systemError(error.localizedDescription)))
                    session.invalidate(errorMessage: "Couldn't read tag. Please hold steady and try again.")
                    return
                }

                guard let uidBytes = self.extractUID(from: firstTag) else {
                    self.finish(with: .failure(NFCScanError.unsupportedTag))
                    session.invalidate(errorMessage: "Unsupported NFC tag.")
                    return
                }

                // Format bytes like "04:A1:B2:C3:D4:E5:F6"
                let uidHex = uidBytes.map { String(format: "%02X", $0) }.joined(separator: ":")
                // Mark complete & resolve BEFORE calling session.invalidate() so
                // didInvalidateWithError can never race ahead and report .cancelled!
                self.finish(with: .success(uidHex))
                session.alertMessage = "Tag recognized!"
                session.invalidate()
            }
        }
    }

    // MARK: - Helpers

    private func extractUID(from tag: NFCTag) -> Data? {
        switch tag {
        case .miFare(let mifareTag):
            // Standard NTAG213/215/216 stickers show up right here with a 7-byte UID.
            return mifareTag.identifier
        case .iso15693(let iso15693Tag):
            return iso15693Tag.identifier
        case .iso7816(let iso7816Tag):
            return iso7816Tag.identifier
        case .feliCa(let felicaTag):
            return felicaTag.currentIDm
        @unknown default:
            return nil
        }
    }

    /// Safely resolves the pending async call at most once (must run on main queue).
    private func finish(with result: Result<String, Error>) {
        guard !didComplete, let activeContinuation = continuation else { return }
        didComplete = true
        continuation = nil
        session = nil
        activeContinuation.resume(with: result)
    }
}
